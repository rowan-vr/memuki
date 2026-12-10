package batches

import (
	"errors"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"testing"

	"github.com/google/uuid"

	"github.com/rowan-vr/memuki/services/sync-server/internal/accounts"
)

var (
	objA = strings.Repeat("a", 64)
	objB = strings.Repeat("b", 64)
)

func putChunk(t *testing.T, s *Store, me accounts.Session, col, obj string, idx int, data string) {
	t.Helper()
	mustOK(t, s.PutMediaChunk(ctx, me.Account, me.Device, col, obj, idx, []byte(data)))
}

func TestMediaUploadResumeAndDownload(t *testing.T) {
	s, _, me := setup(t, 0)
	col := uuid.NewString()
	push(t, s, me, col, uuid.NewString(), []byte("x"))
	if _, err := s.Media(ctx, me.Account, me.Device, col, objA); !errors.Is(err, ErrNotFound) {
		t.Errorf("before upload: %v", err)
	}

	// An interrupted upload: the server tells which chunks it has.
	putChunk(t, s, me, col, objA, 1, "two")
	o, err := s.Media(ctx, me.Account, me.Device, col, objA)
	mustOK(t, err)
	if o.Chunks != 0 || o.Bytes != 3 || !slices.Equal(o.Staged, []int{1}) {
		t.Errorf("staged: %+v", o)
	}
	if err := s.CommitMedia(ctx, me.Account, me.Device, col, objA, 2); !errors.Is(err, ErrStale) {
		t.Errorf("commit with a chunk missing: %v", err)
	}
	if _, err := s.MediaChunk(ctx, me.Account, me.Device, col, objA, 1); !errors.Is(err, ErrNotFound) {
		t.Errorf("chunk before commit: %v", err)
	}
	if list, _ := s.MediaList(ctx, me.Account, me.Device, col, false); len(list) != 0 {
		t.Errorf("listed before commit: %+v", list)
	}
	if list, _ := s.MediaList(ctx, me.Account, me.Device, col, true); len(list) != 1 ||
		list[0].Chunks != 0 || !slices.Equal(list[0].Staged, []int{1}) {
		t.Errorf("staged list: %+v", list)
	}

	putChunk(t, s, me, col, objA, 0, "one")
	mustOK(t, s.CommitMedia(ctx, me.Account, me.Device, col, objA, 2))
	mustOK(t, s.CommitMedia(ctx, me.Account, me.Device, col, objA, 2)) // again: no-op
	// A chunk of a complete file is ignored.
	putChunk(t, s, me, col, objA, 0, "changed")
	if d, err := s.MediaChunk(ctx, me.Account, me.Device, col, objA, 0); err != nil || string(d) != "one" {
		t.Errorf("chunk 0: %q %v", d, err)
	}
	if _, err := s.MediaChunk(ctx, me.Account, me.Device, col, objA, 2); !errors.Is(err, ErrNotFound) {
		t.Errorf("chunk past the end: %v", err)
	}
	list, err := s.MediaList(ctx, me.Account, me.Device, col, false)
	mustOK(t, err)
	if len(list) != 1 || list[0].ID != objA || list[0].Chunks != 2 || list[0].Bytes != 6 {
		t.Errorf("list: %+v", list)
	}
	if list, _ := s.MediaList(ctx, me.Account, me.Device, col, true); len(list) != 1 || len(list[0].Staged) != 0 {
		t.Errorf("staged list after commit: %+v", list)
	}
	cols, _ := s.Collections(ctx, me.Account, me.Device)
	if cols[0].MediaBytes != 6 || cols[0].Bytes != 1 {
		t.Errorf("collection sizes: %+v", cols[0])
	}
	if used, _, _ := s.Usage(ctx, me.Account); used != 7 {
		t.Errorf("usage %d", used)
	}

	mustOK(t, s.DeleteMedia(ctx, me.Account, me.Device, col, objA))
	if err := s.DeleteMedia(ctx, me.Account, me.Device, col, objA); !errors.Is(err, ErrNotFound) {
		t.Errorf("second delete: %v", err)
	}
	if _, err := os.Stat(filepath.Join(s.mediaDir, col, objA)); !os.IsNotExist(err) {
		t.Errorf("files left: %v", err)
	}
	if used, _, _ := s.Usage(ctx, me.Account); used != 1 {
		t.Errorf("usage after delete %d", used)
	}
}

func TestMediaQuotaCountsStagedChunks(t *testing.T) {
	s, _, me := setup(t, 1)
	col := uuid.NewString()
	push(t, s, me, col, uuid.NewString(), []byte("x"))
	putChunk(t, s, me, col, objA, 0, strings.Repeat("x", 600<<10))
	err := s.PutMediaChunk(ctx, me.Account, me.Device, col, objB, 0, make([]byte, 600<<10))
	if !errors.Is(err, ErrQuota) {
		t.Errorf("over quota: %v", err)
	}
	if _, err := os.Stat(filepath.Join(s.mediaDir, col, objB)); !os.IsNotExist(err) {
		t.Errorf("refused chunk written: %v", err)
	}
}

func TestMediaOnlyForTheOwner(t *testing.T) {
	s, pool, me := setup(t, 0)
	other := signUp(t, pool)
	col := uuid.NewString()
	push(t, s, me, col, uuid.NewString(), []byte("x"))
	putChunk(t, s, me, col, objA, 0, "mine")
	mustOK(t, s.CommitMedia(ctx, me.Account, me.Device, col, objA, 1))

	if _, err := s.MediaList(ctx, other.Account, other.Device, col, false); !errors.Is(err, ErrNotFound) {
		t.Errorf("list: %v", err)
	}
	if _, err := s.Media(ctx, other.Account, other.Device, col, objA); !errors.Is(err, ErrNotFound) {
		t.Errorf("media: %v", err)
	}
	if err := s.PutMediaChunk(ctx, other.Account, other.Device, col, objB, 0, []byte("x")); !errors.Is(err, ErrNotFound) {
		t.Errorf("put: %v", err)
	}
	if err := s.CommitMedia(ctx, other.Account, other.Device, col, objA, 1); !errors.Is(err, ErrNotFound) {
		t.Errorf("commit: %v", err)
	}
	if _, err := s.MediaChunk(ctx, other.Account, other.Device, col, objA, 0); !errors.Is(err, ErrNotFound) {
		t.Errorf("chunk: %v", err)
	}
	if err := s.DeleteMedia(ctx, other.Account, other.Device, col, objA); !errors.Is(err, ErrNotFound) {
		t.Errorf("delete: %v", err)
	}
	// Malformed IDs never reach the file system.
	for _, bad := range [][2]string{{"../x", objA}, {col, "../../etc"}, {col, strings.ToUpper(objA)}} {
		if err := s.PutMediaChunk(ctx, me.Account, me.Device, bad[0], bad[1], 0, []byte("x")); !errors.Is(err, ErrNotFound) {
			t.Errorf("put %v: %v", bad, err)
		}
		if _, err := s.Media(ctx, me.Account, me.Device, bad[0], bad[1]); !errors.Is(err, ErrNotFound) {
			t.Errorf("media %v: %v", bad, err)
		}
		if err := s.CommitMedia(ctx, me.Account, me.Device, bad[0], bad[1], 1); !errors.Is(err, ErrNotFound) {
			t.Errorf("commit %v: %v", bad, err)
		}
		if _, err := s.MediaChunk(ctx, me.Account, me.Device, bad[0], bad[1], 0); !errors.Is(err, ErrNotFound) {
			t.Errorf("chunk %v: %v", bad, err)
		}
		if err := s.DeleteMedia(ctx, me.Account, me.Device, bad[0], bad[1]); !errors.Is(err, ErrNotFound) {
			t.Errorf("delete %v: %v", bad, err)
		}
	}
	if _, err := s.MediaList(ctx, me.Account, me.Device, "nope", false); !errors.Is(err, ErrNotFound) {
		t.Errorf("list of a bad ID: %v", err)
	}
	// A signed-out device is refused.
	if _, err := accounts.NewStore(pool).SignOut(ctx, me.Account, me.Device); err != nil {
		t.Fatal(err)
	}
	if _, err := s.MediaList(ctx, me.Account, me.Device, col, false); !errors.Is(err, ErrSignedOut) {
		t.Errorf("signed out: %v", err)
	}
}

func TestDeletingACollectionOrAccountRemovesItsMedia(t *testing.T) {
	s, pool, me := setup(t, 0)
	col, kept := uuid.NewString(), uuid.NewString()
	for _, c := range []string{col, kept} {
		push(t, s, me, c, uuid.NewString(), []byte("x"))
		putChunk(t, s, me, c, objA, 0, "data")
	}
	mustOK(t, s.Delete(ctx, me.Account, me.Device, col))
	if _, err := os.Stat(filepath.Join(s.mediaDir, col)); !os.IsNotExist(err) {
		t.Errorf("deleted collection's media left: %v", err)
	}
	if _, err := os.Stat(filepath.Join(s.mediaDir, kept, objA, "0")); err != nil {
		t.Errorf("other collection's media: %v", err)
	}

	// Files of a collection gone from the database (an account deleted, or a
	// crash before its files went) are swept; others and stray names stay.
	stray := filepath.Join(s.mediaDir, "not-a-collection")
	mustOK(t, os.MkdirAll(stray, 0o700))
	other := signUp(t, pool)
	theirs := uuid.NewString()
	push(t, s, other, theirs, uuid.NewString(), []byte("x"))
	putChunk(t, s, other, theirs, objA, 0, "data")
	mustOK(t, accounts.NewStore(pool).DeleteAccount(ctx, other.Account))
	mustOK(t, s.SweepMedia(ctx))
	if _, err := os.Stat(filepath.Join(s.mediaDir, theirs)); !os.IsNotExist(err) {
		t.Errorf("deleted account's media left: %v", err)
	}
	for _, p := range []string{filepath.Join(s.mediaDir, kept), stray} {
		if _, err := os.Stat(p); err != nil {
			t.Errorf("%s swept: %v", p, err)
		}
	}
}

func TestSweepWithoutMediaDirectory(t *testing.T) {
	s, _, _ := setup(t, 0)
	s.mediaDir = filepath.Join(t.TempDir(), "missing")
	mustOK(t, s.SweepMedia(ctx))
}

func TestMediaDatabaseFailures(t *testing.T) {
	s, pool, me := setup(t, 0)
	pool.Close()
	col := uuid.NewString()
	if _, err := s.MediaList(ctx, me.Account, me.Device, col, false); err == nil {
		t.Error("list")
	}
	if _, err := s.Media(ctx, me.Account, me.Device, col, objA); err == nil {
		t.Error("media")
	}
	if err := s.PutMediaChunk(ctx, me.Account, me.Device, col, objA, 0, []byte("x")); err == nil {
		t.Error("put")
	}
	if err := s.CommitMedia(ctx, me.Account, me.Device, col, objA, 1); err == nil {
		t.Error("commit")
	}
	if _, err := s.MediaChunk(ctx, me.Account, me.Device, col, objA, 0); err == nil {
		t.Error("chunk")
	}
	if err := s.DeleteMedia(ctx, me.Account, me.Device, col, objA); err == nil {
		t.Error("delete")
	}
	mustOK(t, os.MkdirAll(filepath.Join(s.mediaDir, col), 0o700))
	if err := s.SweepMedia(ctx); err == nil {
		t.Error("sweep")
	}
}
