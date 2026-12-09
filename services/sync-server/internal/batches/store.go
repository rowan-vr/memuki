// Package batches keeps the change batches of synced collections. Batches are
// encrypted by the client; the server only orders and serves them.
package batches

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

var (
	// ErrNotFound means the collection belongs to another account, or (on a
	// pull) does not exist yet. The two are not told apart.
	ErrNotFound = errors.New("no such collection")
	// ErrSignedOut means the device has been signed out since its access token
	// was issued.
	ErrSignedOut = errors.New("device signed out")
	// ErrQuota means the batch would take the account over its storage quota.
	ErrQuota = errors.New("storage quota reached")
	// ErrCompacted means a pull asked for batches a snapshot replaced.
	ErrCompacted = errors.New("batches replaced by a snapshot")
	// ErrStale means a snapshot commit is incomplete, or not newer than the
	// current snapshot.
	ErrStale = errors.New("snapshot incomplete or out of date")
)

const (
	// MaxBatch bounds one batch's data.
	MaxBatch = 1 << 20
	// pageBatches and pageBytes bound one pull; the batch that crosses
	// pageBytes is still sent, so a page always makes progress.
	pageBatches = 500
	pageBytes   = 8 << 20
)

// Store keeps collections and their batches.
type Store struct {
	db *pgxpool.Pool
	// quotaMB is the default storage quota in MiB; 0 means no limit.
	quotaMB int64
	// mediaDir holds the chunks of media files.
	mediaDir string
}

// NewStore returns a Store on db. quotaMB is the storage quota, in MiB, of
// accounts without their own (0 for no limit). Media files are kept in
// mediaDir.
func NewStore(db *pgxpool.Pool, quotaMB int64, mediaDir string) *Store {
	return &Store{db: db, quotaMB: quotaMB, mediaDir: mediaDir}
}

// Batch is one pushed batch.
type Batch struct {
	Seq  int64
	ID   string
	Data []byte
}

// Collection is a synced collection of an account.
type Collection struct {
	ID         string
	Seq, Bytes int64
	Created    time.Time
	// WrappedKey is the collection's key, wrapped by the client; nil until set.
	WrappedKey []byte
	// SnapshotSeq and SnapshotBytes describe the latest snapshot; 0 without one.
	SnapshotSeq, SnapshotBytes int64
	// MediaBytes is the size of its media files, uploaded or being uploaded.
	MediaBytes int64
}

// Snapshot is a collection's committed snapshot.
type Snapshot struct {
	UploadID   string
	Seq, Bytes int64
	Chunks     int
}

// signedIn checks that the device still exists, so a signed-out device stops
// syncing at once instead of when its access token expires.
func signedIn(ctx context.Context, q interface {
	QueryRow(context.Context, string, ...any) pgx.Row
}, account, device string) error {
	var ok bool
	err := q.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM devices WHERE id = $1 AND account_id = $2)`,
		device, account).Scan(&ok)
	if err == nil && !ok {
		err = ErrSignedOut
	}
	return err
}

// Push stores a batch in a collection, claiming the collection for the account
// on its first push, and returns the batch's sequence number. Pushing a batch
// ID again returns the number it got the first time.
func (s *Store) Push(ctx context.Context, account, device, collection, id string, data []byte) (int64, error) {
	tx, err := s.db.Begin(ctx)
	if err != nil {
		return 0, err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := signedIn(ctx, tx, account, device); err != nil {
		return 0, err
	}
	// Locking the account orders its pushes, so two can't both fit the quota.
	var quotaMB int64
	if err := tx.QueryRow(ctx, `SELECT coalesce(storage_quota_mb, $2) FROM accounts WHERE id = $1 FOR UPDATE`,
		account, s.quotaMB).Scan(&quotaMB); err != nil {
		return 0, err
	}
	if _, err := tx.Exec(ctx, `INSERT INTO collections (id, account_id) VALUES ($1, $2)
		ON CONFLICT DO NOTHING`, collection, account); err != nil {
		return 0, err
	}
	// The row lock taken here orders pushes to a collection, so sequence
	// numbers commit in order and a pull never skips one still in flight.
	var seq int64
	err = tx.QueryRow(ctx, `UPDATE collections SET seq = seq + 1, bytes = bytes + $3
		WHERE id = $1 AND account_id = $2 RETURNING seq`, collection, account, len(data)).Scan(&seq)
	if errors.Is(err, pgx.ErrNoRows) {
		return 0, ErrNotFound
	}
	if err != nil {
		return 0, err
	}
	var earlier int64
	err = tx.QueryRow(ctx, `SELECT seq FROM batches WHERE collection_id = $1 AND id = $2`,
		collection, id).Scan(&earlier)
	if err == nil {
		// A retry: the rollback undoes the counter update. A retry of a batch a
		// snapshot replaced is stored again, which pulls apply as a no-op.
		return earlier, nil
	}
	if !errors.Is(err, pgx.ErrNoRows) {
		return 0, err
	}
	if quotaMB > 0 {
		used, err := s.used(ctx, tx, account) // includes this batch, added above
		if err != nil {
			return 0, err
		}
		if used > quotaMB<<20 {
			return 0, ErrQuota
		}
	}
	if _, err := tx.Exec(ctx, `INSERT INTO batches (collection_id, seq, id, data) VALUES ($1, $2, $3, $4)`,
		collection, seq, id, data); err != nil {
		return 0, err
	}
	return seq, tx.Commit(ctx)
}

// Pull returns a collection's batches after sequence number after, oldest
// first, and whether more follow.
func (s *Store) Pull(ctx context.Context, account, device, collection string, after int64) ([]Batch, bool, error) {
	if err := signedIn(ctx, s.db, account, device); err != nil {
		return nil, false, err
	}
	var latest, snapshot int64
	err := s.db.QueryRow(ctx, `SELECT c.seq, coalesce(s.seq, 0) FROM collections c
		LEFT JOIN snapshots s ON s.collection_id = c.id
		WHERE c.id = $1 AND c.account_id = $2`, collection, account).Scan(&latest, &snapshot)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, false, ErrNotFound
	}
	if err != nil {
		return nil, false, err
	}
	if after < snapshot {
		return nil, false, ErrCompacted
	}
	rows, err := s.db.Query(ctx, `SELECT seq, id, data FROM batches
		WHERE collection_id = $1 AND seq > $2 ORDER BY seq LIMIT $3`, collection, after, pageBatches)
	if err != nil {
		return nil, false, err
	}
	defer rows.Close()
	var page []Batch
	size := 0
	for size < pageBytes && rows.Next() {
		var b Batch
		if err := rows.Scan(&b.Seq, &b.ID, &b.Data); err != nil {
			return nil, false, err
		}
		page = append(page, b)
		size += len(b.Data)
	}
	if err := rows.Err(); err != nil {
		return nil, false, err
	}
	last := after
	if len(page) > 0 {
		last = page[len(page)-1].Seq
	}
	return page, last < latest, nil
}

// Collections lists an account's synced collections.
func (s *Store) Collections(ctx context.Context, account, device string) ([]Collection, error) {
	if err := signedIn(ctx, s.db, account, device); err != nil {
		return nil, err
	}
	rows, err := s.db.Query(ctx, `SELECT c.id, c.seq, c.bytes, c.created_at, c.wrapped_key,
		coalesce(s.seq, 0), coalesce(s.bytes, 0),
		coalesce((SELECT sum(k.bytes) FROM media_chunks k WHERE k.collection_id = c.id), 0)
		FROM collections c LEFT JOIN snapshots s ON s.collection_id = c.id
		WHERE c.account_id = $1 ORDER BY c.created_at, c.id`, account)
	if err != nil {
		return nil, err
	}
	return pgx.CollectRows(rows, func(row pgx.CollectableRow) (Collection, error) {
		var c Collection
		err := row.Scan(&c.ID, &c.Seq, &c.Bytes, &c.Created, &c.WrappedKey, &c.SnapshotSeq, &c.SnapshotBytes, &c.MediaBytes)
		return c, err
	})
}

// SetKey sets a collection's wrapped key unless it has one, claiming the
// collection for the account like a push, and returns the key it has.
func (s *Store) SetKey(ctx context.Context, account, device, collection string, wrapped []byte) ([]byte, error) {
	if err := signedIn(ctx, s.db, account, device); err != nil {
		return nil, err
	}
	var key []byte
	err := s.db.QueryRow(ctx, `INSERT INTO collections AS c (id, account_id, wrapped_key) VALUES ($1, $2, $3)
		ON CONFLICT (id) DO UPDATE SET wrapped_key = coalesce(c.wrapped_key, excluded.wrapped_key)
		WHERE c.account_id = excluded.account_id
		RETURNING wrapped_key`, collection, account, wrapped).Scan(&key)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, ErrNotFound // another account's collection
	}
	return key, err
}

// Delete removes a collection of the account, its batches and its media from
// the server.
// The next push to its ID starts it again from sequence number 1.
func (s *Store) Delete(ctx context.Context, account, device, collection string) error {
	if err := signedIn(ctx, s.db, account, device); err != nil {
		return err
	}
	tag, err := s.db.Exec(ctx, `DELETE FROM collections WHERE id = $1 AND account_id = $2`, collection, account)
	if err == nil && tag.RowsAffected() == 0 {
		err = ErrNotFound
	}
	if err != nil {
		return err
	}
	// A crash before this leaves files that SweepMedia removes.
	return s.removeCollectionMedia(collection)
}

// PutChunk stores chunk index of snapshot upload upload. Index 0 starts the
// upload, dropping the chunks of any other unfinished one. Chunks being
// uploaded count towards the quota.
func (s *Store) PutChunk(ctx context.Context, account, device, collection, upload string, index int, data []byte) error {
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
	var ok bool
	if err := tx.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM collections WHERE id = $1 AND account_id = $2)`,
		collection, account).Scan(&ok); err != nil {
		return err
	}
	if !ok {
		return ErrNotFound
	}
	if index == 0 {
		if _, err := tx.Exec(ctx, `DELETE FROM snapshot_chunks c WHERE c.collection_id = $1 AND c.upload_id <> $2
			AND c.upload_id IS DISTINCT FROM (SELECT upload_id FROM snapshots WHERE collection_id = $1)`,
			collection, upload); err != nil {
			return err
		}
	}
	if _, err := tx.Exec(ctx, `INSERT INTO snapshot_chunks (collection_id, upload_id, idx, data) VALUES ($1, $2, $3, $4)
		ON CONFLICT (collection_id, upload_id, idx) DO UPDATE SET data = excluded.data`,
		collection, upload, index, data); err != nil {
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
	return tx.Commit(ctx)
}

// used is the account's batches, snapshots and media plus snapshot chunks
// being uploaded.
func (s *Store) used(ctx context.Context, tx pgx.Tx, account string) (int64, error) {
	var used int64
	err := tx.QueryRow(ctx, `SELECT coalesce((SELECT sum(bytes) FROM collections WHERE account_id = $1), 0)
		+ coalesce((SELECT sum(octet_length(k.data)) FROM snapshot_chunks k
			JOIN collections c ON c.id = k.collection_id
			LEFT JOIN snapshots s ON s.collection_id = k.collection_id
			WHERE c.account_id = $1 AND k.upload_id IS DISTINCT FROM s.upload_id), 0)
		+ `+mediaUsed,
		account).Scan(&used)
	return used, err
}

// CommitSnapshot makes upload, with chunks 0 to chunks-1, the collection's
// snapshot at batch seq: it replaces the previous snapshot and deletes the
// batches up to seq.
func (s *Store) CommitSnapshot(ctx context.Context, account, device, collection, upload string, seq int64, chunks int) error {
	tx, err := s.db.Begin(ctx)
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback(ctx) }()
	if err := signedIn(ctx, tx, account, device); err != nil {
		return err
	}
	// The collection's row lock orders this with pushes to it.
	var latest, current int64
	err = tx.QueryRow(ctx, `SELECT c.seq, coalesce((SELECT seq FROM snapshots WHERE collection_id = c.id), 0)
		FROM collections c WHERE c.id = $1 AND c.account_id = $2 FOR UPDATE`, collection, account).Scan(&latest, &current)
	if errors.Is(err, pgx.ErrNoRows) {
		return ErrNotFound
	}
	if err != nil {
		return err
	}
	var count, maxIdx, size int64
	if err := tx.QueryRow(ctx, `SELECT count(*), coalesce(max(idx), -1), coalesce(sum(octet_length(data)), 0)
		FROM snapshot_chunks WHERE collection_id = $1 AND upload_id = $2`, collection, upload).Scan(&count, &maxIdx, &size); err != nil {
		return err
	}
	if seq > latest || seq <= current || chunks < 1 || count != int64(chunks) || maxIdx != int64(chunks-1) {
		return ErrStale
	}
	var batchBytes, oldBytes int64
	if err := tx.QueryRow(ctx, `WITH gone AS (DELETE FROM batches WHERE collection_id = $1 AND seq <= $2 RETURNING data)
		SELECT coalesce(sum(octet_length(data)), 0) FROM gone`, collection, seq).Scan(&batchBytes); err != nil {
		return err
	}
	if err := tx.QueryRow(ctx, `SELECT coalesce((SELECT bytes FROM snapshots WHERE collection_id = $1), 0)`,
		collection).Scan(&oldBytes); err != nil {
		return err
	}
	if _, err := tx.Exec(ctx, `DELETE FROM snapshot_chunks WHERE collection_id = $1 AND upload_id <> $2`,
		collection, upload); err != nil {
		return err
	}
	if _, err := tx.Exec(ctx, `INSERT INTO snapshots (collection_id, upload_id, seq, chunks, bytes) VALUES ($1, $2, $3, $4, $5)
		ON CONFLICT (collection_id) DO UPDATE SET upload_id = excluded.upload_id, seq = excluded.seq,
		chunks = excluded.chunks, bytes = excluded.bytes, created_at = now()`,
		collection, upload, seq, chunks, size); err != nil {
		return err
	}
	if _, err := tx.Exec(ctx, `UPDATE collections SET bytes = bytes - $2 - $3 + $4 WHERE id = $1`,
		collection, batchBytes, oldBytes, size); err != nil {
		return err
	}
	return tx.Commit(ctx)
}

// Snapshot returns the collection's committed snapshot; ErrNotFound without
// one.
func (s *Store) Snapshot(ctx context.Context, account, device, collection string) (Snapshot, error) {
	var snap Snapshot
	if err := signedIn(ctx, s.db, account, device); err != nil {
		return snap, err
	}
	err := s.db.QueryRow(ctx, `SELECT s.upload_id, s.seq, s.chunks, s.bytes FROM snapshots s
		JOIN collections c ON c.id = s.collection_id WHERE c.id = $1 AND c.account_id = $2`,
		collection, account).Scan(&snap.UploadID, &snap.Seq, &snap.Chunks, &snap.Bytes)
	if errors.Is(err, pgx.ErrNoRows) {
		err = ErrNotFound
	}
	return snap, err
}

// Chunk returns chunk index of the committed snapshot upload; ErrNotFound
// once another snapshot replaced it.
func (s *Store) Chunk(ctx context.Context, account, device, collection, upload string, index int) ([]byte, error) {
	if err := signedIn(ctx, s.db, account, device); err != nil {
		return nil, err
	}
	var data []byte
	err := s.db.QueryRow(ctx, `SELECT k.data FROM snapshot_chunks k
		JOIN snapshots s ON s.collection_id = k.collection_id AND s.upload_id = k.upload_id
		JOIN collections c ON c.id = k.collection_id
		WHERE k.collection_id = $1 AND k.upload_id = $2 AND k.idx = $3 AND c.account_id = $4`,
		collection, upload, index, account).Scan(&data)
	if errors.Is(err, pgx.ErrNoRows) {
		err = ErrNotFound
	}
	return data, err
}

// Usage is the size of all of an account's batches, snapshots and media, and
// its quota in bytes (0 for no limit).
func (s *Store) Usage(ctx context.Context, account string) (used, quota int64, err error) {
	err = s.db.QueryRow(ctx, `SELECT coalesce((SELECT sum(bytes) FROM collections WHERE account_id = $1), 0)
		+ `+mediaUsed+`,
		coalesce(storage_quota_mb, $2) << 20 FROM accounts WHERE id = $1`, account, s.quotaMB).Scan(&used, &quota)
	return used, quota, err
}

// mediaUsed is the SQL for the size of account $1's media chunks.
const mediaUsed = `coalesce((SELECT sum(k.bytes) FROM media_chunks k
	JOIN collections c ON c.id = k.collection_id WHERE c.account_id = $1), 0)`
