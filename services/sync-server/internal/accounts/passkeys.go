package accounts

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

// ErrNotFound means a passkey, account, or passkey session does not exist.
var ErrNotFound = errors.New("not found")

// ErrTaken means a passkey's credential ID is already registered.
var ErrTaken = errors.New("passkey already registered")

// ChallengeAge is how long a passkey sign-in may take from begin to finish.
const ChallengeAge = 5 * time.Minute

// Passkey is a registered WebAuthn credential.
type Passkey struct {
	ID, PublicKey               []byte
	SignCount                   uint32
	BackupEligible, BackupState bool
}

// SaveChallenge keeps a passkey ceremony's session data until it finishes.
func (s *Store) SaveChallenge(ctx context.Context, data []byte) (string, error) {
	var id string
	err := s.db.QueryRow(ctx, `INSERT INTO webauthn_sessions (data) VALUES ($1) RETURNING id`, data).Scan(&id)
	return id, err
}

// TakeChallenge returns and deletes a ceremony's session data, if it is
// younger than ChallengeAge.
func (s *Store) TakeChallenge(ctx context.Context, id string) ([]byte, error) {
	var data []byte
	err := s.db.QueryRow(ctx, `DELETE FROM webauthn_sessions WHERE id = $1 AND created_at > now() - $2::interval
		RETURNING data`, id, ChallengeAge).Scan(&data)
	return data, notFound(err)
}

// CreatePasskeyAccount makes an account with the given ID, registers its first
// passkey, and signs a device in, unless kind is empty (an app signs in later
// with SignInAccount).
func (s *Store) CreatePasskeyAccount(ctx context.Context, account string, p Passkey, kind string, name []byte) (Session, error) {
	var session Session
	err := pgx.BeginFunc(ctx, s.db, func(tx pgx.Tx) error {
		if _, err := tx.Exec(ctx, `INSERT INTO accounts (id) VALUES ($1)`, account); err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, `INSERT INTO passkeys (credential_id, account_id, public_key, sign_count, backup_eligible, backup_state)
			VALUES ($1, $2, $3, $4, $5, $6)`, p.ID, account, p.PublicKey, int64(p.SignCount), p.BackupEligible, p.BackupState); err != nil {
			return err
		}
		if kind == "" {
			return nil
		}
		var err error
		session, err = addDevice(ctx, tx, account, kind, name)
		return err
	})
	if pgErr, ok := errors.AsType[*pgconn.PgError](err); ok && pgErr.Code == "23505" {
		return Session{}, ErrTaken
	}
	return session, err
}

// Passkeys returns an account's passkeys.
func (s *Store) Passkeys(ctx context.Context, account string) ([]Passkey, error) {
	rows, err := s.db.Query(ctx, `SELECT credential_id, public_key, sign_count, backup_eligible, backup_state
		FROM passkeys WHERE account_id = $1`, account)
	if err != nil {
		return nil, err
	}
	return pgx.CollectRows(rows, func(row pgx.CollectableRow) (Passkey, error) {
		var p Passkey
		var count int64
		err := row.Scan(&p.ID, &p.PublicKey, &count, &p.BackupEligible, &p.BackupState)
		p.SignCount = uint32(count)
		return p, err
	})
}

// PasskeySignIn records a verified passkey sign-in (its new signature counter
// and backup state) and signs a device in to the passkey's account.
func (s *Store) PasskeySignIn(ctx context.Context, p Passkey, kind string, name []byte) (Session, error) {
	var session Session
	err := pgx.BeginFunc(ctx, s.db, func(tx pgx.Tx) error {
		var account string
		err := tx.QueryRow(ctx, passkeyUsed, p.ID, int64(p.SignCount), p.BackupState).Scan(&account)
		if err != nil {
			return notFound(err)
		}
		session, err = addDevice(ctx, tx, account, kind, name)
		return err
	})
	return session, err
}

const passkeyUsed = `UPDATE passkeys SET sign_count = $2, backup_state = $3, last_used_at = now()
	WHERE credential_id = $1 RETURNING account_id`

// PasskeyUsed records a verified passkey use (its new signature counter and
// backup state) and returns the passkey's account.
func (s *Store) PasskeyUsed(ctx context.Context, p Passkey) (string, error) {
	var account string
	err := s.db.QueryRow(ctx, passkeyUsed, p.ID, int64(p.SignCount), p.BackupState).Scan(&account)
	return account, notFound(err)
}

func notFound(err error) error {
	if errors.Is(err, pgx.ErrNoRows) {
		return ErrNotFound
	}
	if pgErr, ok := errors.AsType[*pgconn.PgError](err); ok && pgErr.Code == "22P02" { // not a UUID
		return ErrNotFound
	}
	return err
}

// SignInAccount signs a device in to an account whose owner has just proven
// it, such as with a passkey. ErrNotFound means the account no longer exists.
func (s *Store) SignInAccount(ctx context.Context, account, kind string, name []byte) (Session, error) {
	var session Session
	err := pgx.BeginFunc(ctx, s.db, func(tx pgx.Tx) error {
		var err error
		session, err = addDevice(ctx, tx, account, kind, name)
		return err
	})
	if pgErr, ok := errors.AsType[*pgconn.PgError](err); ok && pgErr.Code == "23503" { // foreign_key_violation
		return Session{}, ErrNotFound
	}
	return session, err
}
