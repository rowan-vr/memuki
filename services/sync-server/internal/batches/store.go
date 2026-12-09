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
}

// NewStore returns a Store on db. quotaMB is the storage quota, in MiB, of
// accounts without their own (0 for no limit).
func NewStore(db *pgxpool.Pool, quotaMB int64) *Store { return &Store{db: db, quotaMB: quotaMB} }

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
		return earlier, nil // a retry: the rollback undoes the counter update
	}
	if !errors.Is(err, pgx.ErrNoRows) {
		return 0, err
	}
	if quotaMB > 0 {
		var used int64 // includes this batch, added above
		if err := tx.QueryRow(ctx, `SELECT sum(bytes) FROM collections WHERE account_id = $1`,
			account).Scan(&used); err != nil {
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
	var latest int64
	err := s.db.QueryRow(ctx, `SELECT seq FROM collections WHERE id = $1 AND account_id = $2`,
		collection, account).Scan(&latest)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil, false, ErrNotFound
	}
	if err != nil {
		return nil, false, err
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
	rows, err := s.db.Query(ctx, `SELECT id, seq, bytes, created_at, wrapped_key FROM collections
		WHERE account_id = $1 ORDER BY created_at, id`, account)
	if err != nil {
		return nil, err
	}
	return pgx.CollectRows(rows, func(row pgx.CollectableRow) (Collection, error) {
		var c Collection
		err := row.Scan(&c.ID, &c.Seq, &c.Bytes, &c.Created, &c.WrappedKey)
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

// Delete removes a collection of the account and its batches from the server.
// The next push to its ID starts it again from sequence number 1.
func (s *Store) Delete(ctx context.Context, account, device, collection string) error {
	if err := signedIn(ctx, s.db, account, device); err != nil {
		return err
	}
	tag, err := s.db.Exec(ctx, `DELETE FROM collections WHERE id = $1 AND account_id = $2`, collection, account)
	if err == nil && tag.RowsAffected() == 0 {
		err = ErrNotFound
	}
	return err
}

// Usage is the size of all of an account's batches, and its quota in bytes
// (0 for no limit).
func (s *Store) Usage(ctx context.Context, account string) (used, quota int64, err error) {
	err = s.db.QueryRow(ctx, `SELECT coalesce((SELECT sum(bytes) FROM collections WHERE account_id = $1), 0),
		coalesce(storage_quota_mb, $2) << 20 FROM accounts WHERE id = $1`, account, s.quotaMB).Scan(&used, &quota)
	return used, quota, err
}
