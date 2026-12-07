package accounts

import (
	"context"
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
	first, created, err := s.SignIn(ctx, "https://idp.example", "user-1", KindWeb, nil)
	if err != nil || !created {
		t.Fatalf("first sign-in: created=%v err=%v", created, err)
	}
	second, created, err := s.SignIn(ctx, "https://idp.example", "user-1", KindApp, []byte("phone"))
	if err != nil || created {
		t.Fatalf("second sign-in: created=%v err=%v", created, err)
	}
	if second.Account != first.Account || second.Device == first.Device {
		t.Errorf("second sign-in %+v after %+v", second, first)
	}
	if n := deviceCount(t, s, first.Account); n != 2 {
		t.Errorf("%d devices, want 2", n)
	}
	other, created, err := s.SignIn(ctx, "https://other.example", "user-1", KindWeb, nil)
	if err != nil || !created || other.Account == first.Account {
		t.Errorf("same subject at another issuer: account %s, created=%v err=%v", other.Account, created, err)
	}
}

func TestSignInRace(t *testing.T) {
	ctx := context.Background()
	s, _ := newStore(t)
	const n = 8
	accounts := make(chan string, n)
	errs := make(chan error, n)
	for range n {
		go func() {
			session, _, err := s.SignIn(ctx, "https://idp.example", "racer", KindWeb, nil)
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
