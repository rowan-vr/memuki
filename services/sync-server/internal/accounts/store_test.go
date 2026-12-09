package accounts

import (
	"context"
	"crypto/rand"
	"errors"
	"testing"
	"time"

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/rowan-vr/memuki/services/sync-server/internal/dbtest"
)

func newStore(t *testing.T) (*Store, *pgxpool.Pool) {
	t.Helper()
	pool := dbtest.Pool(t)
	return NewStore(pool), pool
}

func create(t *testing.T, s *Store, kind string) Session {
	t.Helper()
	session, err := s.CreateAccount(context.Background(), kind, []byte("name"))
	if err != nil {
		t.Fatal(err)
	}
	return session
}

func deviceCount(t *testing.T, s *Store, account string) int {
	t.Helper()
	devices, err := s.Devices(context.Background(), account)
	if err != nil {
		t.Fatal(err)
	}
	return len(devices)
}

func TestCreateAccount(t *testing.T) {
	s, _ := newStore(t)
	session := create(t, s, KindApp)
	devices, err := s.Devices(context.Background(), session.Account)
	if err != nil {
		t.Fatal(err)
	}
	if len(devices) != 1 || devices[0].ID != session.Device || devices[0].Kind != KindApp || string(devices[0].Name) != "name" {
		t.Errorf("devices = %+v", devices)
	}
	if session.Refresh == "" {
		t.Error("no refresh token")
	}
}

func TestRefreshRotatesAndCatchesReuse(t *testing.T) {
	ctx := context.Background()
	s, _ := newStore(t)
	first := create(t, s, KindApp)

	second, err := s.Refresh(ctx, first.Refresh)
	if err != nil {
		t.Fatal(err)
	}
	if second.Refresh == first.Refresh || second.Device != first.Device || second.Account != first.Account {
		t.Fatalf("refresh returned %+v after %+v", second, first)
	}
	third, err := s.Refresh(ctx, second.Refresh)
	if err != nil {
		t.Fatalf("new token rejected: %v", err)
	}

	if _, err := s.Refresh(ctx, first.Refresh); !errors.Is(err, ErrInvalidToken) {
		t.Fatalf("reused token: err = %v, want ErrInvalidToken", err)
	}
	if n := deviceCount(t, s, first.Account); n != 0 {
		t.Errorf("device still signed in after token reuse (%d devices)", n)
	}
	if _, err := s.Refresh(ctx, third.Refresh); !errors.Is(err, ErrInvalidToken) {
		t.Errorf("latest token of a revoked device: err = %v", err)
	}
}

func TestRefreshRejectsUnknownAndBrowserTokens(t *testing.T) {
	ctx := context.Background()
	s, _ := newStore(t)
	if _, err := s.Refresh(ctx, "unknown"); !errors.Is(err, ErrInvalidToken) {
		t.Errorf("unknown token: err = %v", err)
	}
	web := create(t, s, KindWeb)
	if _, err := s.Refresh(ctx, web.Refresh); !errors.Is(err, ErrInvalidToken) {
		t.Errorf("browser token: err = %v", err)
	}
	if _, err := s.WebSession(ctx, web.Refresh); err != nil {
		t.Errorf("browser session ended by a refresh attempt: %v", err)
	}
}

func TestWebSession(t *testing.T) {
	ctx := context.Background()
	s, pool := newStore(t)
	web := create(t, s, KindWeb)
	got, err := s.WebSession(ctx, web.Refresh)
	if err != nil {
		t.Fatal(err)
	}
	if got.Account != web.Account || got.Device != web.Device {
		t.Errorf("session = %+v, want %+v", got, web)
	}

	app := create(t, s, KindApp)
	if _, err := s.WebSession(ctx, app.Refresh); !errors.Is(err, ErrInvalidToken) {
		t.Errorf("app token as browser session: err = %v", err)
	}

	backdate(t, pool, web.Device, "created_at")
	if _, err := s.WebSession(ctx, web.Refresh); !errors.Is(err, ErrInvalidToken) {
		t.Errorf("expired browser session: err = %v", err)
	}
}

// backdate moves a device's refresh token timestamp past the 30-day limits.
func backdate(t *testing.T, pool *pgxpool.Pool, device, column string) {
	t.Helper()
	if _, err := pool.Exec(context.Background(),
		`UPDATE refresh_tokens SET `+column+` = now() - interval '31 days' WHERE device_id = $1`, device); err != nil {
		t.Fatal(err)
	}
}

func TestSignOut(t *testing.T) {
	ctx := context.Background()
	s, _ := newStore(t)
	mine := create(t, s, KindApp)
	theirs := create(t, s, KindApp)

	for name, device := range map[string]string{"another account's device": theirs.Device, "not a UUID": "nope"} {
		found, err := s.SignOut(ctx, mine.Account, device)
		if err != nil || found {
			t.Errorf("%s: found=%v err=%v", name, found, err)
		}
	}
	if deviceCount(t, s, theirs.Account) != 1 {
		t.Error("signed out another account's device")
	}

	found, err := s.SignOut(ctx, mine.Account, mine.Device)
	if err != nil || !found {
		t.Fatalf("own device: found=%v err=%v", found, err)
	}
	if _, err := s.Refresh(ctx, mine.Refresh); !errors.Is(err, ErrInvalidToken) {
		t.Errorf("refresh after sign-out: err = %v", err)
	}
}

func TestCleanup(t *testing.T) {
	ctx := context.Background()
	s, pool := newStore(t)
	oldWeb := create(t, s, KindWeb)
	freshWeb := create(t, s, KindWeb)
	app := create(t, s, KindApp)
	next, err := s.Refresh(ctx, app.Refresh) // app.Refresh is now used
	if err != nil {
		t.Fatal(err)
	}
	backdate(t, pool, oldWeb.Device, "created_at")
	if err := s.StartEnrollment(ctx, app.Account, []byte("sealed")); err != nil {
		t.Fatal(err)
	}
	if _, err := pool.Exec(ctx, `UPDATE enrollments SET created_at = now() - interval '6 minutes' WHERE account_id = $1`,
		app.Account); err != nil {
		t.Fatal(err)
	}
	if _, err := pool.Exec(ctx, `UPDATE refresh_tokens SET used_at = now() - interval '31 days'
		WHERE device_id = $1 AND used_at IS NOT NULL`, app.Device); err != nil {
		t.Fatal(err)
	}

	if _, _, err := s.Cleanup(ctx); err != nil {
		t.Fatal(err)
	}
	if deviceCount(t, s, oldWeb.Account) != 0 {
		t.Error("expired browser session kept")
	}
	if deviceCount(t, s, freshWeb.Account) != 1 {
		t.Error("fresh browser session removed")
	}
	var used int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM refresh_tokens WHERE device_id = $1 AND used_at IS NOT NULL`,
		app.Device).Scan(&used); err != nil {
		t.Fatal(err)
	}
	if used != 0 {
		t.Errorf("%d old used tokens kept", used)
	}
	if _, err := s.Refresh(ctx, next.Refresh); err != nil {
		t.Errorf("current token removed by cleanup: %v", err)
	}
	var enrollments int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM enrollments WHERE account_id = $1`, app.Account).Scan(&enrollments); err != nil {
		t.Fatal(err)
	}
	if enrollments != 0 {
		t.Error("expired enrollment kept")
	}
}

func TestRunCleanupStopsWithContext(t *testing.T) {
	s, _ := newStore(t)
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})
	go func() { s.RunCleanup(ctx, time.Hour); close(done) }()
	cancel()
	<-done
}

func TestSignInCreatesAccountOnce(t *testing.T) {
	ctx := context.Background()
	s, _ := newStore(t)
	issuer, otherIssuer := "https://"+rand.Text()+".example", "https://"+rand.Text()+".example"
	first, created, err := s.SignIn(ctx, issuer, "user-1", KindWeb, nil)
	if err != nil || !created {
		t.Fatalf("first sign-in: created=%v err=%v", created, err)
	}
	second, created, err := s.SignIn(ctx, issuer, "user-1", KindApp, []byte("phone"))
	if err != nil || created {
		t.Fatalf("second sign-in: created=%v err=%v", created, err)
	}
	if second.Account != first.Account || second.Device == first.Device {
		t.Errorf("second sign-in %+v after %+v", second, first)
	}
	if n := deviceCount(t, s, first.Account); n != 2 {
		t.Errorf("%d devices, want 2", n)
	}
	other, created, err := s.SignIn(ctx, otherIssuer, "user-1", KindWeb, nil)
	if err != nil || !created || other.Account == first.Account {
		t.Errorf("same subject at another issuer: account %s, created=%v err=%v", other.Account, created, err)
	}
}

func TestSignInRace(t *testing.T) {
	ctx := context.Background()
	s, _ := newStore(t)
	const n = 8
	subject := rand.Text()
	accounts := make(chan string, n)
	errs := make(chan error, n)
	for range n {
		go func() {
			session, _, err := s.SignIn(ctx, "https://idp.example", subject, KindWeb, nil)
			errs <- err
			accounts <- session.Account
		}()
	}
	seen := map[string]bool{}
	for range n {
		if err := <-errs; err != nil {
			t.Error(err)
		}
		seen[<-accounts] = true
	}
	if len(seen) != 1 {
		t.Errorf("one identity made %d accounts", len(seen))
	}
}

func TestChallengeUsedOnceAndExpires(t *testing.T) {
	ctx := context.Background()
	s, pool := newStore(t)
	id, err := s.SaveChallenge(ctx, []byte("session"))
	if err != nil {
		t.Fatal(err)
	}
	if data, err := s.TakeChallenge(ctx, id); err != nil || string(data) != "session" {
		t.Fatalf("take: %q, %v", data, err)
	}
	for name, id := range map[string]string{"taken twice": id, "not a UUID": "nope"} {
		if _, err := s.TakeChallenge(ctx, id); !errors.Is(err, ErrNotFound) {
			t.Errorf("%s: err = %v", name, err)
		}
	}

	old, err := s.SaveChallenge(ctx, []byte("old"))
	if err != nil {
		t.Fatal(err)
	}
	if _, err := pool.Exec(ctx, `UPDATE webauthn_sessions SET created_at = now() - interval '6 minutes' WHERE id = $1`, old); err != nil {
		t.Fatal(err)
	}
	if _, err := s.TakeChallenge(ctx, old); !errors.Is(err, ErrNotFound) {
		t.Errorf("expired: err = %v", err)
	}
	if _, _, err := s.Cleanup(ctx); err != nil {
		t.Fatal(err)
	}
	var left int
	if err := pool.QueryRow(ctx, `SELECT count(*) FROM webauthn_sessions WHERE id = $1`, old).Scan(&left); err != nil || left != 0 {
		t.Errorf("%d expired ceremonies left after cleanup (%v)", left, err)
	}
}

func TestPasskeyAccount(t *testing.T) {
	ctx := context.Background()
	s, _ := newStore(t)
	key := Passkey{ID: []byte(rand.Text()), PublicKey: []byte("pk"), SignCount: 1, BackupEligible: true}

	created, err := s.CreatePasskeyAccount(ctx, newUUID(t, s), key, KindWeb, nil)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := s.CreatePasskeyAccount(ctx, newUUID(t, s), key, KindWeb, nil); !errors.Is(err, ErrTaken) {
		t.Errorf("same passkey for a second account: err = %v", err)
	}

	key.SignCount, key.BackupState = 7, true
	signedIn, err := s.PasskeySignIn(ctx, key, KindApp, nil)
	if err != nil || signedIn.Account != created.Account {
		t.Fatalf("sign in: %+v, %v", signedIn, err)
	}
	passkeys, err := s.Passkeys(ctx, created.Account)
	if err != nil || len(passkeys) != 1 || passkeys[0].SignCount != 7 || !passkeys[0].BackupState || !passkeys[0].BackupEligible {
		t.Errorf("passkeys = %+v, %v", passkeys, err)
	}

	if _, err := s.PasskeySignIn(ctx, Passkey{ID: []byte("unknown")}, KindWeb, nil); !errors.Is(err, ErrNotFound) {
		t.Errorf("unknown passkey: err = %v", err)
	}
}

func newUUID(t *testing.T, s *Store) string {
	t.Helper()
	var id string
	if err := s.db.QueryRow(context.Background(), `SELECT gen_random_uuid()`).Scan(&id); err != nil {
		t.Fatal(err)
	}
	return id
}

func TestSignInAccountAndVerified(t *testing.T) {
	ctx := context.Background()
	s, _ := newStore(t)
	account := newUUID(t, s)
	if _, err := s.CreatePasskeyAccount(ctx, account, Passkey{ID: []byte(rand.Text()), PublicKey: []byte("pk")}, "", nil); err != nil {
		t.Fatal(err)
	}
	if n := deviceCount(t, s, account); n != 0 {
		t.Errorf("account created without a kind has %d devices", n)
	}

	session, err := s.SignInAccount(ctx, account, KindApp, []byte("name"))
	if err != nil || deviceCount(t, s, account) != 1 {
		t.Fatalf("sign in: %+v, %v", session, err)
	}
	if at, err := s.Verified(ctx, session.Account, session.Device); err != nil || time.Since(at) > time.Minute {
		t.Errorf("verified %v, %v; want just now", at, err)
	}
	if _, err := s.Verified(ctx, newUUID(t, s), session.Device); !errors.Is(err, ErrNotFound) {
		t.Errorf("another account's device: err = %v", err)
	}
	if _, err := s.SignInAccount(ctx, newUUID(t, s), KindApp, nil); !errors.Is(err, ErrNotFound) {
		t.Errorf("account that doesn't exist: err = %v", err)
	}
}
