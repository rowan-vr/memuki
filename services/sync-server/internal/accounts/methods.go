package accounts

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

// ErrLastMethod means removing a sign-in method would leave none.
var ErrLastMethod = errors.New("an account needs at least one sign-in method")

// Identity is a provider sign-in linked to an account.
type Identity struct {
	Issuer, Subject string
	Created         time.Time
}

// PasskeyInfo is a passkey as the account page lists it.
type PasskeyInfo struct {
	ID                []byte
	Created, LastUsed time.Time
}

// Methods lists an account's sign-in methods, oldest first.
func (s *Store) Methods(ctx context.Context, account string) ([]Identity, []PasskeyInfo, error) {
	rows, err := s.db.Query(ctx, `SELECT issuer, subject, created_at FROM identities
		WHERE account_id = $1 ORDER BY created_at, issuer, subject`, account)
	if err != nil {
		return nil, nil, err
	}
	identities, err := pgx.CollectRows(rows, func(row pgx.CollectableRow) (Identity, error) {
		var i Identity
		return i, row.Scan(&i.Issuer, &i.Subject, &i.Created)
	})
	if err != nil {
		return nil, nil, err
	}
	rows, err = s.db.Query(ctx, `SELECT credential_id, created_at, last_used_at FROM passkeys
		WHERE account_id = $1 ORDER BY created_at, credential_id`, account)
	if err != nil {
		return nil, nil, err
	}
	passkeys, err := pgx.CollectRows(rows, func(row pgx.CollectableRow) (PasskeyInfo, error) {
		var p PasskeyInfo
		return p, row.Scan(&p.ID, &p.Created, &p.LastUsed)
	})
	return identities, passkeys, err
}

// IdentityAccount returns the account a provider identity belongs to.
func (s *Store) IdentityAccount(ctx context.Context, issuer, subject string) (string, error) {
	var account string
	err := s.db.QueryRow(ctx, `SELECT account_id FROM identities WHERE issuer = $1 AND subject = $2`,
		issuer, subject).Scan(&account)
	return account, notFound(err)
}

// LinkIdentity adds a provider identity to an account. An identity that
// already belongs to another account is ErrTaken; one already on this account
// is left as it is.
func (s *Store) LinkIdentity(ctx context.Context, account, issuer, subject string) error {
	tag, err := s.db.Exec(ctx, `INSERT INTO identities (issuer, subject, account_id) VALUES ($1, $2, $3)
		ON CONFLICT (issuer, subject) DO NOTHING`, issuer, subject, account)
	if err != nil || tag.RowsAffected() == 1 {
		return err
	}
	owner, err := s.IdentityAccount(ctx, issuer, subject)
	if err == nil && owner != account {
		return ErrTaken
	}
	return err
}

// AddPasskey registers another passkey for an account.
func (s *Store) AddPasskey(ctx context.Context, account string, p Passkey) error {
	_, err := s.db.Exec(ctx, `INSERT INTO passkeys (credential_id, account_id, public_key, sign_count, backup_eligible, backup_state)
		VALUES ($1, $2, $3, $4, $5, $6)`, p.ID, account, p.PublicKey, int64(p.SignCount), p.BackupEligible, p.BackupState)
	if pgErr, ok := errors.AsType[*pgconn.PgError](err); ok && pgErr.Code == "23505" {
		return ErrTaken
	}
	return err
}

// UnlinkIdentity removes a provider identity from an account, unless it is the
// account's last sign-in method.
func (s *Store) UnlinkIdentity(ctx context.Context, account, issuer, subject string) error {
	return s.removeMethod(ctx, account, `DELETE FROM identities WHERE account_id = $1 AND issuer = $2 AND subject = $3`, issuer, subject)
}

// RemovePasskey removes a passkey from an account, unless it is the account's
// last sign-in method.
func (s *Store) RemovePasskey(ctx context.Context, account string, id []byte) error {
	return s.removeMethod(ctx, account, `DELETE FROM passkeys WHERE account_id = $1 AND credential_id = $2`, id)
}

func (s *Store) removeMethod(ctx context.Context, account, query string, args ...any) error {
	return pgx.BeginFunc(ctx, s.db, func(tx pgx.Tx) error {
		// Locking the account serialises removals, so two at once can't remove
		// the last two methods.
		var count int
		err := tx.QueryRow(ctx, `SELECT (SELECT count(*) FROM identities WHERE account_id = a.id)
			+ (SELECT count(*) FROM passkeys WHERE account_id = a.id) FROM accounts a WHERE id = $1 FOR UPDATE`, account).Scan(&count)
		if err != nil {
			return notFound(err)
		}
		tag, err := tx.Exec(ctx, query, append([]any{account}, args...)...)
		switch {
		case err != nil:
			return err
		case tag.RowsAffected() == 0:
			return ErrNotFound
		case count <= 1:
			return ErrLastMethod
		}
		return nil
	})
}

// Verify records that a device has just confirmed it's the account's owner.
func (s *Store) Verify(ctx context.Context, device string) error {
	_, err := s.db.Exec(ctx, `UPDATE devices SET verified_at = now() WHERE id = $1`, device)
	return err
}

// DeleteAccount deletes an account with its sign-in methods, devices, and
// tokens.
func (s *Store) DeleteAccount(ctx context.Context, account string) error {
	_, err := s.db.Exec(ctx, `DELETE FROM accounts WHERE id = $1`, account)
	return err
}

// Verified returns when a device of an account last signed in or confirmed
// it's the owner. ErrNotFound means the device has been signed out.
func (s *Store) Verified(ctx context.Context, account, device string) (time.Time, error) {
	var at time.Time
	err := s.db.QueryRow(ctx, `SELECT verified_at FROM devices WHERE id = $1 AND account_id = $2`,
		device, account).Scan(&at)
	return at, notFound(err)
}
