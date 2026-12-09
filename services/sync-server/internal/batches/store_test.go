package batches

import (
	"context"
	"errors"
	"fmt"
	"sync"
	"testing"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/rowan-vr/memuki/services/sync-server/internal/accounts"
	"github.com/rowan-vr/memuki/services/sync-server/internal/dbtest"
)

var ctx = context.Background()

func setup(t *testing.T, quotaMB int64) (*Store, *pgxpool.Pool, accounts.Session) {
	t.Helper()
	pool := dbtest.Pool(t)
	return NewStore(pool, quotaMB, t.TempDir()), pool, signUp(t, pool)
}

func signUp(t *testing.T, pool *pgxpool.Pool) accounts.Session {
	t.Helper()
	session, err := accounts.NewStore(pool).CreateAccount(ctx, accounts.KindApp, nil)
	if err != nil {
		t.Fatal(err)
	}
	return session
}

func push(t *testing.T, s *Store, me accounts.Session, collection, id string, data []byte) int64 {
	t.Helper()
	seq, err := s.Push(ctx, me.Account, me.Device, collection, id, data)
	if err != nil {
		t.Fatal(err)
	}
	return seq
}

func TestPushAndPull(t *testing.T) {
	s, _, me := setup(t, 0)
	col := uuid.NewString()
	if _, _, err := s.Pull(ctx, me.Account, me.Device, col, 0); !errors.Is(err, ErrNotFound) {
		t.Errorf("pull before the first push: %v", err)
	}
	first := uuid.NewString()
	if seq := push(t, s, me, col, first, []byte("one")); seq != 1 {
		t.Errorf("first seq %d", seq)
	}
	if seq := push(t, s, me, col, first, []byte("one")); seq != 1 {
		t.Errorf("retried push: seq %d, want 1", seq)
	}
	if seq := push(t, s, me, col, uuid.NewString(), []byte("two!")); seq != 2 {
		t.Errorf("second seq %d", seq)
	}

	page, more, err := s.Pull(ctx, me.Account, me.Device, col, 0)
	if err != nil || more || len(page) != 2 || page[0].ID != first || string(page[1].Data) != "two!" {
		t.Errorf("pull all: %+v more %v err %v", page, more, err)
	}
	page, _, _ = s.Pull(ctx, me.Account, me.Device, col, 1)
	if len(page) != 1 || page[0].Seq != 2 {
		t.Errorf("pull after 1: %+v", page)
	}
	if page, more, _ = s.Pull(ctx, me.Account, me.Device, col, 2); len(page) != 0 || more {
		t.Errorf("pull at the end: %+v more %v", page, more)
	}

	cols, err := s.Collections(ctx, me.Account, me.Device)
	if err != nil || len(cols) != 1 || cols[0].ID != col || cols[0].Seq != 2 || cols[0].Bytes != 7 {
		t.Errorf("collections: %+v %v", cols, err)
	}
	if used, quota, err := s.Usage(ctx, me.Account); used != 7 || quota != 0 || err != nil {
		t.Errorf("usage %d quota %d err %v", used, quota, err)
	}
}

func TestPullPages(t *testing.T) {
	s, _, me := setup(t, 0)
	col := uuid.NewString()
	for range pageBatches + 1 {
		push(t, s, me, col, uuid.NewString(), []byte("x"))
	}
	page, more, err := s.Pull(ctx, me.Account, me.Device, col, 0)
	if err != nil || len(page) != pageBatches || !more {
		t.Fatalf("first page: %d batches, more %v, err %v", len(page), more, err)
	}
	page, more, _ = s.Pull(ctx, me.Account, me.Device, col, page[len(page)-1].Seq)
	if len(page) != 1 || more {
		t.Errorf("second page: %d batches, more %v", len(page), more)
	}

	// The batch that crosses the byte limit ends the page.
	big := uuid.NewString()
	for range 9 {
		push(t, s, me, big, uuid.NewString(), make([]byte, MaxBatch))
	}
	page, more, _ = s.Pull(ctx, me.Account, me.Device, big, 0)
	if len(page) != 8 || !more {
		t.Errorf("large batches: %d in the page, more %v", len(page), more)
	}
}

func TestConcurrentPushesGetEveryNumberOnce(t *testing.T) {
	s, _, me := setup(t, 0)
	col := uuid.NewString()
	var wg sync.WaitGroup
	seqs := make([]int64, 20)
	errs := make([]error, len(seqs))
	for i := range seqs {
		wg.Go(func() {
			seqs[i], errs[i] = s.Push(ctx, me.Account, me.Device, col, uuid.NewString(), fmt.Appendf(nil, "%d", i))
		})
	}
	wg.Wait()
	seen := map[int64]bool{}
	for i, seq := range seqs {
		if errs[i] != nil || seq < 1 || seq > int64(len(seqs)) || seen[seq] {
			t.Errorf("push %d: seq %d err %v", i, seq, errs[i])
		}
		seen[seq] = true
	}
}

func TestOnlyTheOwnerReachesACollection(t *testing.T) {
	s, pool, me := setup(t, 0)
	other := signUp(t, pool)
	col := uuid.NewString()
	push(t, s, me, col, uuid.NewString(), []byte("mine"))
	if _, err := s.Push(ctx, other.Account, other.Device, col, uuid.NewString(), nil); !errors.Is(err, ErrNotFound) {
		t.Errorf("push to another account's collection: %v", err)
	}
	if _, _, err := s.Pull(ctx, other.Account, other.Device, col, 0); !errors.Is(err, ErrNotFound) {
		t.Errorf("pull from another account's collection: %v", err)
	}
	if err := s.Delete(ctx, other.Account, other.Device, col); !errors.Is(err, ErrNotFound) {
		t.Errorf("delete another account's collection: %v", err)
	}
	if cols, _ := s.Collections(ctx, other.Account, other.Device); len(cols) != 0 {
		t.Errorf("other account lists %+v", cols)
	}
	// A device of one account can't act for another account.
	if _, err := s.Collections(ctx, other.Account, me.Device); !errors.Is(err, ErrSignedOut) {
		t.Errorf("mismatched device: %v", err)
	}
}

func TestSignedOutDeviceIsRefused(t *testing.T) {
	s, pool, me := setup(t, 0)
	col := uuid.NewString()
	push(t, s, me, col, uuid.NewString(), []byte("x"))
	if _, err := accounts.NewStore(pool).SignOut(ctx, me.Account, me.Device); err != nil {
		t.Fatal(err)
	}
	if _, err := s.Push(ctx, me.Account, me.Device, col, uuid.NewString(), nil); !errors.Is(err, ErrSignedOut) {
		t.Errorf("push: %v", err)
	}
	if _, _, err := s.Pull(ctx, me.Account, me.Device, col, 0); !errors.Is(err, ErrSignedOut) {
		t.Errorf("pull: %v", err)
	}
	if _, err := s.Collections(ctx, me.Account, me.Device); !errors.Is(err, ErrSignedOut) {
		t.Errorf("collections: %v", err)
	}
	if err := s.Delete(ctx, me.Account, me.Device, col); !errors.Is(err, ErrSignedOut) {
		t.Errorf("delete: %v", err)
	}
}

func TestQuota(t *testing.T) {
	s, pool, me := setup(t, 1)
	col := uuid.NewString()
	first := uuid.NewString()
	push(t, s, me, col, first, make([]byte, 600<<10))
	// The quota counts every collection of the account.
	if _, err := s.Push(ctx, me.Account, me.Device, uuid.NewString(), uuid.NewString(), make([]byte, 600<<10)); !errors.Is(err, ErrQuota) {
		t.Errorf("over quota: %v", err)
	}
	if seq := push(t, s, me, col, first, make([]byte, 600<<10)); seq != 1 {
		t.Errorf("retry over quota: seq %d", seq)
	}
	if used, quota, _ := s.Usage(ctx, me.Account); used != 600<<10 || quota != 1<<20 {
		t.Errorf("refused batch counted: used %d quota %d", used, quota)
	}

	// An account's own quota overrides the server's; 0 means no limit.
	if _, err := pool.Exec(ctx, `UPDATE accounts SET storage_quota_mb = 0 WHERE id = $1`, me.Account); err != nil {
		t.Fatal(err)
	}
	push(t, s, me, col, uuid.NewString(), make([]byte, 600<<10))
	if used, quota, _ := s.Usage(ctx, me.Account); used != 1200<<10 || quota != 0 {
		t.Errorf("without limit: used %d quota %d", used, quota)
	}
	if _, err := pool.Exec(ctx, `UPDATE accounts SET storage_quota_mb = 2 WHERE id = $1`, me.Account); err != nil {
		t.Fatal(err)
	}
	if _, quota, _ := s.Usage(ctx, me.Account); quota != 2<<20 {
		t.Errorf("own quota %d", quota)
	}
}

func TestDelete(t *testing.T) {
	s, _, me := setup(t, 0)
	col := uuid.NewString()
	push(t, s, me, col, uuid.NewString(), []byte("x"))
	push(t, s, me, col, uuid.NewString(), []byte("y"))
	if err := s.Delete(ctx, me.Account, me.Device, col); err != nil {
		t.Fatal(err)
	}
	if err := s.Delete(ctx, me.Account, me.Device, col); !errors.Is(err, ErrNotFound) {
		t.Errorf("second delete: %v", err)
	}
	if used, _, _ := s.Usage(ctx, me.Account); used != 0 {
		t.Errorf("usage after delete %d", used)
	}
	// The next push starts the collection again.
	if seq := push(t, s, me, col, uuid.NewString(), []byte("z")); seq != 1 {
		t.Errorf("seq after delete %d", seq)
	}
}

func TestDatabaseFailures(t *testing.T) {
	s, pool, me := setup(t, 0)
	pool.Close()
	col := uuid.NewString()
	if _, err := s.Push(ctx, me.Account, me.Device, col, uuid.NewString(), nil); err == nil {
		t.Error("push")
	}
	if _, _, err := s.Pull(ctx, me.Account, me.Device, col, 0); err == nil {
		t.Error("pull")
	}
	if _, err := s.Collections(ctx, me.Account, me.Device); err == nil {
		t.Error("collections")
	}
	if err := s.Delete(ctx, me.Account, me.Device, col); err == nil {
		t.Error("delete")
	}
	if _, _, err := s.Usage(ctx, me.Account); err == nil {
		t.Error("usage")
	}
}

func mustOK(t *testing.T, err error) {
	t.Helper()
	if err != nil {
		t.Fatal(err)
	}
}

func TestSnapshot(t *testing.T) {
	s, _, me := setup(t, 1)
	col := uuid.NewString()
	for _, d := range []string{"aaaa", "bbbb", "cccc"} {
		push(t, s, me, col, uuid.NewString(), []byte(d))
	}
	if _, err := s.Snapshot(ctx, me.Account, me.Device, col); !errors.Is(err, ErrNotFound) {
		t.Fatalf("before any snapshot: %v", err)
	}
	// An unfinished upload is dropped when the next one starts.
	abandoned, upload := uuid.NewString(), uuid.NewString()
	mustOK(t, s.PutChunk(ctx, me.Account, me.Device, col, abandoned, 0, []byte("zzzzzzzzzz")))
	mustOK(t, s.PutChunk(ctx, me.Account, me.Device, col, upload, 0, []byte("ss")))
	if err := s.CommitSnapshot(ctx, me.Account, me.Device, col, upload, 2, 2); !errors.Is(err, ErrStale) {
		t.Errorf("commit with a chunk missing: %v", err)
	}
	mustOK(t, s.PutChunk(ctx, me.Account, me.Device, col, upload, 1, []byte("s")))
	if err := s.CommitSnapshot(ctx, me.Account, me.Device, col, upload, 4, 2); !errors.Is(err, ErrStale) {
		t.Errorf("commit past the latest batch: %v", err)
	}
	mustOK(t, s.CommitSnapshot(ctx, me.Account, me.Device, col, upload, 2, 2))
	if err := s.CommitSnapshot(ctx, me.Account, me.Device, col, upload, 2, 2); !errors.Is(err, ErrStale) {
		t.Errorf("commit at the same seq again: %v", err)
	}

	if _, _, err := s.Pull(ctx, me.Account, me.Device, col, 1); !errors.Is(err, ErrCompacted) {
		t.Errorf("pull behind the snapshot: %v", err)
	}
	page, more, err := s.Pull(ctx, me.Account, me.Device, col, 2)
	if err != nil || more || len(page) != 1 || page[0].Seq != 3 {
		t.Errorf("pull after the snapshot: %v %v %v", page, more, err)
	}
	snap, err := s.Snapshot(ctx, me.Account, me.Device, col)
	if err != nil || snap != (Snapshot{UploadID: upload, Seq: 2, Bytes: 3, Chunks: 2}) {
		t.Errorf("snapshot: %+v %v", snap, err)
	}
	if d, err := s.Chunk(ctx, me.Account, me.Device, col, upload, 1); err != nil || string(d) != "s" {
		t.Errorf("chunk: %q %v", d, err)
	}
	if _, err := s.Chunk(ctx, me.Account, me.Device, col, abandoned, 0); !errors.Is(err, ErrNotFound) {
		t.Errorf("chunk of the dropped upload: %v", err)
	}
	cols, err := s.Collections(ctx, me.Account, me.Device)
	mustOK(t, err)
	if c := cols[0]; c.Bytes != 4+3 || c.SnapshotSeq != 2 || c.SnapshotBytes != 3 {
		t.Errorf("collection: %+v", c)
	}

	// A newer snapshot replaces the old one and its chunks.
	next := uuid.NewString()
	mustOK(t, s.PutChunk(ctx, me.Account, me.Device, col, next, 0, []byte("tttt")))
	mustOK(t, s.CommitSnapshot(ctx, me.Account, me.Device, col, next, 3, 1))
	if _, err := s.Chunk(ctx, me.Account, me.Device, col, upload, 0); !errors.Is(err, ErrNotFound) {
		t.Errorf("chunk of the replaced snapshot: %v", err)
	}
	if used, _, _ := s.Usage(ctx, me.Account); used != 4 {
		t.Errorf("usage after the second snapshot: %d", used)
	}

	// Chunks being uploaded count towards the quota.
	if err := s.PutChunk(ctx, me.Account, me.Device, col, uuid.NewString(), 0, make([]byte, 1<<20)); !errors.Is(err, ErrQuota) {
		t.Errorf("chunk over the quota: %v", err)
	}

	other := signUp(t, s.db)
	if _, err := s.Snapshot(ctx, other.Account, other.Device, col); !errors.Is(err, ErrNotFound) {
		t.Errorf("another account's snapshot: %v", err)
	}
	if err := s.PutChunk(ctx, other.Account, other.Device, col, uuid.NewString(), 0, []byte("x")); !errors.Is(err, ErrNotFound) {
		t.Errorf("chunk to another account's collection: %v", err)
	}
	if err := s.CommitSnapshot(ctx, other.Account, other.Device, col, next, 3, 1); !errors.Is(err, ErrNotFound) {
		t.Errorf("commit to another account's collection: %v", err)
	}
	if _, err := s.Chunk(ctx, other.Account, other.Device, col, next, 0); !errors.Is(err, ErrNotFound) {
		t.Errorf("another account's chunk: %v", err)
	}
}
