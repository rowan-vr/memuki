// Package accounts keeps accounts, their devices, and refresh tokens.
package accounts

import (
	"context"
	"errors"
	"log/slog"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/rowan-vr/memuki/services/sync-server/internal/auth"
)

// ErrInvalidToken means a refresh token is unknown, already used, or belongs
// to a device that has signed out.
var ErrInvalidToken = errors.New("invalid refresh token")

// Device kinds, as stored.
const (
	KindApp = "app"
	KindWeb = "web"
)

const (
	// WebSessionAge is how long a browser stays signed in to the account page.
	WebSessionAge = 30 * 24 * time.Hour
	// UsedTokenAge is how long a used refresh token is kept to catch its reuse.
	UsedTokenAge = 30 * 24 * time.Hour
)

// Session is a signed-in device and its current refresh token.
type Session struct {
	Account, Device, Refresh string
	// Verified is when the device last signed in or confirmed it's the
	// account's owner (browser sessions only).
	Verified time.Time
}

// Device is a signed-in app or browser.
type Device struct {
	ID, Kind          string
	Name              []byte
	Created, LastSeen time.Time
}

// Store reads and writes accounts in PostgreSQL.
type Store struct {
	db *pgxpool.Pool
}

// NewStore returns a store on db.
func NewStore(db *pgxpool.Pool) *Store { return &Store{db: db} }

// CreateAccount makes an account and signs a first device in to it.
func (s *Store) CreateAccount(ctx context.Context, kind string, name []byte) (Session, error) {
	var session Session
	err := pgx.BeginFunc(ctx, s.db, func(tx pgx.Tx) error {
		if err := tx.QueryRow(ctx, `INSERT INTO accounts DEFAULT VALUES RETURNING id`).Scan(&session.Account); err != nil {
			return err
		}
		var err error
		session, err = addDevice(ctx, tx, session.Account, kind, name)
		return err
	})
	return session, err
}

// SignIn signs a device in with a provider identity (issuer and subject). An
// identity the server has not seen gets a new account; created reports that.
func (s *Store) SignIn(ctx context.Context, issuer, subject, kind string, name []byte) (session Session, created bool, err error) {
	// Two first sign-ins with the same identity can race; the loser of the
	// insert finds the winner's account on its second pass.
	for range 2 {
		err = pgx.BeginFunc(ctx, s.db, func(tx pgx.Tx) error {
			var account string
			err := tx.QueryRow(ctx, `SELECT account_id FROM identities WHERE issuer = $1 AND subject = $2`,
				issuer, subject).Scan(&account)
			if errors.Is(err, pgx.ErrNoRows) {
				created = true
				if err := tx.QueryRow(ctx, `INSERT INTO accounts DEFAULT VALUES RETURNING id`).Scan(&account); err != nil {
					return err
				}
				_, err = tx.Exec(ctx, `INSERT INTO identities (issuer, subject, account_id) VALUES ($1, $2, $3)`,
					issuer, subject, account)
			}
			if err != nil {
				return err
			}
			session, err = addDevice(ctx, tx, account, kind, name)
			return err
		})
		if pgErr, ok := errors.AsType[*pgconn.PgError](err); !ok || pgErr.Code != "23505" { // unique_violation
			return session, created, err
		}
		created = false
	}
	return session, created, err
}

func addDevice(ctx context.Context, tx pgx.Tx, account, kind string, name []byte) (Session, error) {
	session := Session{Account: account}
	if err := tx.QueryRow(ctx, `INSERT INTO devices (account_id, kind, name) VALUES ($1, $2, $3) RETURNING id`,
		account, kind, name).Scan(&session.Device); err != nil {
		return Session{}, err
	}
	token, hash := auth.NewRefreshToken()
	if _, err := tx.Exec(ctx, `INSERT INTO refresh_tokens (hash, device_id) VALUES ($1, $2)`, hash, session.Device); err != nil {
		return Session{}, err
	}
	session.Refresh = token
	return session, nil
}

// Refresh swaps a refresh token for a new one. Reusing a token signs its
// device out, because only a copy of the token can be used twice.
func (s *Store) Refresh(ctx context.Context, token string) (Session, error) {
	var session Session
	reused := false
	err := pgx.BeginFunc(ctx, s.db, func(tx pgx.Tx) error {
		var usedAt *time.Time
		err := tx.QueryRow(ctx, `SELECT d.account_id, d.id, r.used_at
			FROM refresh_tokens r JOIN devices d ON d.id = r.device_id
			WHERE r.hash = $1 AND d.kind = 'app' FOR UPDATE OF r`, auth.HashToken(token)).Scan(&session.Account, &session.Device, &usedAt)
		if errors.Is(err, pgx.ErrNoRows) {
			return ErrInvalidToken
		}
		if err != nil {
			return err
		}
		if usedAt != nil {
			reused = true
			_, err := tx.Exec(ctx, `DELETE FROM devices WHERE id = $1`, session.Device)
			return err
		}
		next, hash := auth.NewRefreshToken()
		if _, err := tx.Exec(ctx, `UPDATE refresh_tokens SET used_at = now() WHERE hash = $1`, auth.HashToken(token)); err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, `INSERT INTO refresh_tokens (hash, device_id) VALUES ($1, $2)`, hash, session.Device); err != nil {
			return err
		}
		if _, err := tx.Exec(ctx, `UPDATE devices SET last_seen_at = now() WHERE id = $1`, session.Device); err != nil {
			return err
		}
		session.Refresh = next
		return nil
	})
	if err != nil {
		return Session{}, err
	}
	if reused {
		return Session{}, ErrInvalidToken
	}
	return session, nil
}

// WebSession returns the browser device a session cookie belongs to, if the
// session is younger than WebSessionAge. Browser tokens live in an HttpOnly
// cookie and are not rotated.
func (s *Store) WebSession(ctx context.Context, token string) (Session, error) {
	session := Session{Refresh: token}
	err := s.db.QueryRow(ctx, `UPDATE devices d SET last_seen_at = now()
		FROM refresh_tokens r
		WHERE r.hash = $1 AND r.used_at IS NULL AND r.device_id = d.id AND d.kind = 'web'
			AND r.created_at > now() - $2::interval
		RETURNING d.account_id, d.id, d.verified_at`, auth.HashToken(token), WebSessionAge).Scan(&session.Account, &session.Device, &session.Verified)
	if errors.Is(err, pgx.ErrNoRows) {
		return Session{}, ErrInvalidToken
	}
	return session, err
}

// SignOut removes a device of an account, with its refresh tokens. It reports
// whether the device existed.
func (s *Store) SignOut(ctx context.Context, account, device string) (bool, error) {
	tag, err := s.db.Exec(ctx, `DELETE FROM devices WHERE id = $1 AND account_id = $2`, device, account)
	if pgErr, ok := errors.AsType[*pgconn.PgError](err); ok && pgErr.Code == "22P02" {
		return false, nil // invalid_text_representation: not a UUID, so no such device
	}
	return tag.RowsAffected() > 0, err
}

// Devices lists an account's signed-in devices, most recently seen first.
func (s *Store) Devices(ctx context.Context, account string) ([]Device, error) {
	rows, err := s.db.Query(ctx, `SELECT id, kind, name, created_at, last_seen_at
		FROM devices WHERE account_id = $1 ORDER BY last_seen_at DESC, id`, account)
	if err != nil {
		return nil, err
	}
	return pgx.CollectRows(rows, func(row pgx.CollectableRow) (Device, error) {
		var d Device
		err := row.Scan(&d.ID, &d.Kind, &d.Name, &d.Created, &d.LastSeen)
		return d, err
	})
}

// Cleanup deletes browser sessions older than WebSessionAge, with their
// devices, used refresh tokens older than UsedTokenAge, and unfinished passkey
// ceremonies.
func (s *Store) Cleanup(ctx context.Context) (devices, tokens int64, err error) {
	tag, err := s.db.Exec(ctx, `DELETE FROM devices d USING refresh_tokens r
		WHERE r.device_id = d.id AND d.kind = 'web' AND r.created_at <= now() - $1::interval`, WebSessionAge)
	if err != nil {
		return 0, 0, err
	}
	devices = tag.RowsAffected()
	tag, err = s.db.Exec(ctx, `DELETE FROM refresh_tokens WHERE used_at <= now() - $1::interval`, UsedTokenAge)
	if err != nil {
		return devices, 0, err
	}
	tokens = tag.RowsAffected()
	_, err = s.db.Exec(ctx, `DELETE FROM webauthn_sessions WHERE created_at <= now() - $1::interval`, ChallengeAge)
	if err != nil {
		return devices, tokens, err
	}
	_, err = s.db.Exec(ctx, `DELETE FROM enrollments WHERE created_at <= now() - $1::interval`, EnrollmentAge)
	return devices, tokens, err
}

// RunCleanup runs Cleanup now and then every interval until ctx ends.
func (s *Store) RunCleanup(ctx context.Context, every time.Duration) {
	for {
		devices, tokens, err := s.Cleanup(ctx)
		switch {
		case err != nil && ctx.Err() == nil:
			slog.ErrorContext(ctx, "account cleanup failed", "err", err)
		case devices+tokens > 0:
			slog.InfoContext(ctx, "account cleanup", "browser_sessions", devices, "used_tokens", tokens)
		}
		select {
		case <-ctx.Done():
			return
		case <-time.After(every):
		}
	}
}
