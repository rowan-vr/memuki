package accounts

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
)

// ErrHasKeys means the account's encryption is already set up.
var ErrHasKeys = errors.New("account already has key slots")

// KeySlot is the account's data key, wrapped by the client for one way to
// unlock it.
type KeySlot struct {
	ID, Kind string
	Wrapped  []byte
	Created  time.Time
	// PasskeyID is the credential ID of a passkey slot's passkey.
	PasskeyID []byte
}

// KeySlots lists the account's key slots, oldest first.
func (s *Store) KeySlots(ctx context.Context, account string) ([]KeySlot, error) {
	rows, err := s.db.Query(ctx, `SELECT id, kind, wrapped, created_at, passkey_id FROM key_slots
		WHERE account_id = $1 ORDER BY created_at, id`, account)
	if err != nil {
		return nil, err
	}
	return pgx.CollectRows(rows, func(row pgx.CollectableRow) (KeySlot, error) {
		var k KeySlot
		err := row.Scan(&k.ID, &k.Kind, &k.Wrapped, &k.Created, &k.PasskeyID)
		return k, err
	})
}

// SetUpKeys stores the account's first slot, a recovery slot. ErrHasKeys
// means another device set the account up first.
func (s *Store) SetUpKeys(ctx context.Context, account string, wrapped []byte) error {
	return pgx.BeginFunc(ctx, s.db, func(tx pgx.Tx) error {
		// Locking the account makes two first devices take turns.
		var any bool
		err := tx.QueryRow(ctx, `SELECT EXISTS (SELECT 1 FROM key_slots WHERE account_id = a.id)
			FROM accounts a WHERE a.id = $1 FOR UPDATE`, account).Scan(&any)
		switch {
		case errors.Is(err, pgx.ErrNoRows):
			return ErrNotFound
		case err != nil:
			return err
		case any:
			return ErrHasKeys
		}
		_, err = tx.Exec(ctx, `INSERT INTO key_slots (account_id, kind, wrapped) VALUES ($1, 'recovery', $2)`,
			account, wrapped)
		return err
	})
}

// ReplaceRecovery replaces the account's recovery slot. ErrNotFound means the
// account has none, so its encryption is not set up.
func (s *Store) ReplaceRecovery(ctx context.Context, account string, wrapped []byte) error {
	tag, err := s.db.Exec(ctx, `UPDATE key_slots SET wrapped = $2, created_at = now()
		WHERE account_id = $1 AND kind = 'recovery'`, account, wrapped)
	if err == nil && tag.RowsAffected() == 0 {
		err = ErrNotFound
	}
	return err
}

// SetPasskeySlot sets the slot of one of the account's passkeys, replacing
// any it had. ErrNotFound means the passkey is not the account's.
func (s *Store) SetPasskeySlot(ctx context.Context, account string, passkey, wrapped []byte) error {
	tag, err := s.db.Exec(ctx, `INSERT INTO key_slots (account_id, kind, wrapped, passkey_id)
		SELECT account_id, 'passkey', $3, credential_id FROM passkeys WHERE credential_id = $2 AND account_id = $1
		ON CONFLICT (passkey_id) DO UPDATE SET wrapped = excluded.wrapped, created_at = now()`,
		account, passkey, wrapped)
	if err == nil && tag.RowsAffected() == 0 {
		err = ErrNotFound
	}
	return err
}

// NameDevice sets a device's name, encrypted by the client.
func (s *Store) NameDevice(ctx context.Context, account, device string, name []byte) error {
	tag, err := s.db.Exec(ctx, `UPDATE devices SET name = $3 WHERE id = $1 AND account_id = $2`,
		device, account, name)
	if err == nil && tag.RowsAffected() == 0 {
		err = ErrNotFound
	}
	return err
}

// EnrollmentAge is how long a code shown to enroll another device works.
const EnrollmentAge = 5 * time.Minute

// StartEnrollment stores the data key sealed for another device to pick up,
// replacing any enrollment in progress.
func (s *Store) StartEnrollment(ctx context.Context, account string, sealed []byte) error {
	_, err := s.db.Exec(ctx, `INSERT INTO enrollments (account_id, sealed) VALUES ($1, $2)
		ON CONFLICT (account_id) DO UPDATE SET sealed = excluded.sealed, created_at = now()`, account, sealed)
	return err
}

// Enrollment returns the account's enrollment in progress. ErrNotFound means
// there is none, or it is older than EnrollmentAge.
func (s *Store) Enrollment(ctx context.Context, account string) ([]byte, error) {
	var sealed []byte
	err := s.db.QueryRow(ctx, `SELECT sealed FROM enrollments
		WHERE account_id = $1 AND created_at > now() - $2::interval`, account, EnrollmentAge).Scan(&sealed)
	if errors.Is(err, pgx.ErrNoRows) {
		err = ErrNotFound
	}
	return sealed, err
}

// EndEnrollment removes the account's enrollment: used, or cancelled.
func (s *Store) EndEnrollment(ctx context.Context, account string) error {
	_, err := s.db.Exec(ctx, `DELETE FROM enrollments WHERE account_id = $1`, account)
	return err
}
