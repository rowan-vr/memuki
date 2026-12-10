package batches

import (
	"context"
	"errors"
	"log/slog"
	"os"
	"path/filepath"
	"regexp"
	"strconv"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// MaxMediaChunks bounds a media file to 4 GiB of 1 MiB chunks.
const MaxMediaChunks = 4096

// objectID is a media object's name: a hex SHA-256 HMAC made by the client.
var objectID = regexp.MustCompile(`^[0-9a-f]{64}$`)

// MediaObject is a media file of a collection.
type MediaObject struct {
	ID     string
	Chunks int // 0 while being uploaded
	Bytes  int64
	Staged []int // the chunks stored so far of a file being uploaded
}

// mediaPath is where a chunk of an object, or with no idx the object or with
// no object the collection, keeps its files. ok is false for a malformed ID,
// which never reaches the file system.
func (s *Store) mediaPath(collection string, object string, idx ...int) (string, bool) {
	if _, err := uuid.Parse(collection); err != nil || (object != "" && !objectID.MatchString(object)) {
		return "", false
	}
	parts := []string{s.mediaDir, collection, object}
	for _, i := range idx {
		parts = append(parts, strconv.Itoa(i))
	}
	return filepath.Join(parts...), true
}

// MediaList lists a collection's committed media files and, with staged,
// those being uploaded with the chunks stored so far.
func (s *Store) MediaList(ctx context.Context, account, device, collection string, staged bool) ([]MediaObject, error) {
	if _, ok := s.mediaPath(collection, ""); !ok {
		return nil, ErrNotFound
	}
	if err := signedIn(ctx, s.db, account, device); err != nil {
		return nil, err
	}
	if err := s.owns(ctx, s.db, account, collection); err != nil {
		return nil, err
	}
	rows, err := s.db.Query(ctx, `SELECT o.id, o.chunks, coalesce(sum(k.bytes), 0),
		coalesce(array_agg(k.idx ORDER BY k.idx) FILTER (WHERE k.idx IS NOT NULL AND o.chunks = 0), '{}')
		FROM media_objects o
		LEFT JOIN media_chunks k ON k.collection_id = o.collection_id AND k.object_id = o.id
		WHERE o.collection_id = $1 AND (o.chunks > 0 OR $2) GROUP BY o.id, o.chunks ORDER BY o.id`, collection, staged)
	if err != nil {
		return nil, err
	}
	return pgx.CollectRows(rows, func(row pgx.CollectableRow) (MediaObject, error) {
		var o MediaObject
		err := row.Scan(&o.ID, &o.Chunks, &o.Bytes, &o.Staged)
		return o, err
	})
}

// Media returns a media file of the collection, committed or being uploaded,
// with the chunks stored so far; ErrNotFound if there is none.
func (s *Store) Media(ctx context.Context, account, device, collection, object string) (MediaObject, error) {
	o := MediaObject{ID: object, Staged: []int{}}
	if _, ok := s.mediaPath(collection, object); !ok {
		return o, ErrNotFound
	}
	if err := signedIn(ctx, s.db, account, device); err != nil {
		return o, err
	}
	err := s.db.QueryRow(ctx, `SELECT o.chunks, coalesce(sum(k.bytes), 0), coalesce(array_agg(k.idx ORDER BY k.idx)
		FILTER (WHERE k.idx IS NOT NULL), '{}')
		FROM media_objects o JOIN collections c ON c.id = o.collection_id
		LEFT JOIN media_chunks k ON k.collection_id = o.collection_id AND k.object_id = o.id
		WHERE o.collection_id = $1 AND o.id = $2 AND c.account_id = $3 GROUP BY o.chunks`,
		collection, object, account).Scan(&o.Chunks, &o.Bytes, &o.Staged)
	if errors.Is(err, pgx.ErrNoRows) {
		err = ErrNotFound
	}
	return o, err
}

// PutMediaChunk stores chunk idx of a media file being uploaded. Chunks count
// towards the quota as they arrive. A chunk of a committed file is ignored:
// the file is already complete.
func (s *Store) PutMediaChunk(ctx context.Context, account, device, collection, object string, idx int, data []byte) error {
	path, ok := s.mediaPath(collection, object, idx)
	if !ok {
		return ErrNotFound
	}
	tx, err := s.db.Begin(ctx)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := signedIn(ctx, tx, account, device); err != nil {
		return err
	}
	var quotaMB int64 // the account lock orders this with pushes, as in Push
	if err := tx.QueryRow(ctx, `SELECT coalesce(storage_quota_mb, $2) FROM accounts WHERE id = $1 FOR UPDATE`,
		account, s.quotaMB).Scan(&quotaMB); err != nil {
		return err
	}
	if err := s.owns(ctx, tx, account, collection); err != nil {
		return err
	}
	var chunks int
	if err := tx.QueryRow(ctx, `INSERT INTO media_objects AS o (collection_id, id) VALUES ($1, $2)
		ON CONFLICT (collection_id, id) DO UPDATE SET chunks = o.chunks RETURNING chunks`,
		collection, object).Scan(&chunks); err != nil {
		return err
	}
	if chunks > 0 {
		return nil
	}
	if _, err := tx.Exec(ctx, `INSERT INTO media_chunks (collection_id, object_id, idx, bytes) VALUES ($1, $2, $3, $4)
		ON CONFLICT (collection_id, object_id, idx) DO UPDATE SET bytes = excluded.bytes`,
		collection, object, idx, len(data)); err != nil {
		return err
	}
	if quotaMB > 0 {
		used, err := s.used(ctx, tx, account)
		if err != nil {
			return err
		}
		if used > quotaMB<<20 {
			return ErrQuota
		}
	}
	// Written before the commit, so a stored row always has its file.
	if err := writeFile(path, data); err != nil {
		return err
	}
	return tx.Commit(ctx)
}

// writeFile writes data to path in full or not at all.
func writeFile(path string, data []byte) error {
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return err
	}
	f, err := os.CreateTemp(filepath.Dir(path), ".tmp-*")
	if err != nil {
		return err
	}
	defer func() { _ = os.Remove(f.Name()) }() // fails once renamed
	if _, err := f.Write(data); err != nil {
		_ = f.Close()
		return err
	}
	if err := f.Sync(); err != nil {
		_ = f.Close()
		return err
	}
	if err := f.Close(); err != nil {
		return err
	}
	return os.Rename(f.Name(), path)
}

// CommitMedia completes the upload of a media file with chunks 0 to chunks-1.
// Committing a committed file again does nothing.
func (s *Store) CommitMedia(ctx context.Context, account, device, collection, object string, chunks int) error {
	if _, ok := s.mediaPath(collection, object); !ok {
		return ErrNotFound
	}
	tx, err := s.db.Begin(ctx)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := signedIn(ctx, tx, account, device); err != nil {
		return err
	}
	var current int
	err = tx.QueryRow(ctx, `SELECT o.chunks FROM media_objects o JOIN collections c ON c.id = o.collection_id
		WHERE o.collection_id = $1 AND o.id = $2 AND c.account_id = $3 FOR UPDATE OF o`,
		collection, object, account).Scan(&current)
	if errors.Is(err, pgx.ErrNoRows) {
		return ErrNotFound
	}
	if err != nil {
		return err
	}
	if current > 0 {
		return nil
	}
	var count, maxIdx int
	if err := tx.QueryRow(ctx, `SELECT count(*), coalesce(max(idx), -1) FROM media_chunks
		WHERE collection_id = $1 AND object_id = $2`, collection, object).Scan(&count, &maxIdx); err != nil {
		return err
	}
	if chunks < 1 || count != chunks || maxIdx != chunks-1 {
		return ErrStale
	}
	if _, err := tx.Exec(ctx, `UPDATE media_objects SET chunks = $3 WHERE collection_id = $1 AND id = $2`,
		collection, object, chunks); err != nil {
		return err
	}
	return tx.Commit(ctx)
}

// MediaChunk returns chunk idx of a committed media file.
func (s *Store) MediaChunk(ctx context.Context, account, device, collection, object string, idx int) ([]byte, error) {
	path, ok := s.mediaPath(collection, object, idx)
	if !ok {
		return nil, ErrNotFound
	}
	if err := signedIn(ctx, s.db, account, device); err != nil {
		return nil, err
	}
	var exists bool
	if err := s.db.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM media_objects o JOIN collections c ON c.id = o.collection_id
		WHERE o.collection_id = $1 AND o.id = $2 AND c.account_id = $3 AND $4 < o.chunks)`,
		collection, object, account, idx).Scan(&exists); err != nil {
		return nil, err
	}
	if !exists {
		return nil, ErrNotFound
	}
	return os.ReadFile(path)
}

// DeleteMedia removes a media file of the collection, committed or not.
func (s *Store) DeleteMedia(ctx context.Context, account, device, collection, object string) error {
	path, ok := s.mediaPath(collection, object)
	if !ok {
		return ErrNotFound
	}
	if err := signedIn(ctx, s.db, account, device); err != nil {
		return err
	}
	tag, err := s.db.Exec(ctx, `DELETE FROM media_objects o USING collections c
		WHERE c.id = o.collection_id AND o.collection_id = $1 AND o.id = $2 AND c.account_id = $3`,
		collection, object, account)
	if err != nil {
		return err
	}
	if tag.RowsAffected() == 0 {
		return ErrNotFound
	}
	return os.RemoveAll(path)
}

// removeCollectionMedia removes the files of a deleted collection.
func (s *Store) removeCollectionMedia(collection string) error {
	path, ok := s.mediaPath(collection, "")
	if !ok {
		return nil
	}
	return os.RemoveAll(path)
}

// SweepMedia removes the media files of collections that no longer exist:
// those of a deleted account, or left by a crash between deleting a
// collection and its files.
//
// shortcut: only whole collections are swept, not single objects whose row
// is gone; sweep objects too if a crash in DeleteMedia ever leaves some.
func (s *Store) SweepMedia(ctx context.Context) error {
	entries, err := os.ReadDir(s.mediaDir)
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	if err != nil {
		return err
	}
	for _, e := range entries {
		if _, err := uuid.Parse(e.Name()); err != nil || !e.IsDir() {
			continue
		}
		var exists bool
		if err := s.db.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM collections WHERE id = $1)`, e.Name()).Scan(&exists); err != nil {
			return err
		}
		if !exists {
			slog.InfoContext(ctx, "removing media of a deleted collection", "collection", e.Name())
			if err := os.RemoveAll(filepath.Join(s.mediaDir, e.Name())); err != nil {
				return err
			}
		}
	}
	return nil
}

// owns checks that the collection exists and belongs to the account.
func (s *Store) owns(ctx context.Context, q interface {
	QueryRow(context.Context, string, ...any) pgx.Row
}, account, collection string) error {
	var ok bool
	if err := q.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM collections WHERE id = $1 AND account_id = $2)`,
		collection, account).Scan(&ok); err != nil {
		return err
	}
	if !ok {
		return ErrNotFound
	}
	return nil
}
