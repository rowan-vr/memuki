package accounts

import (
	"context"
	"crypto/rand"
	"errors"
	"testing"
	"time"
)

func TestMethods(t *testing.T) {
	ctx := context.Background()
	s, pool := newStore(t)
	iss, sub := "https://"+rand.Text()+".example", rand.Text()
	web, _, err := s.SignIn(ctx, iss, sub, KindWeb, nil)
	if err != nil {
		t.Fatal(err)
	}
	key := Passkey{ID: []byte(rand.Text()), PublicKey: []byte("pk")}
	if err := s.AddPasskey(ctx, web.Account, key); err != nil {
		t.Fatal(err)
	}
	if err := s.AddPasskey(ctx, web.Account, key); !errors.Is(err, ErrTaken) {
		t.Errorf("same passkey twice: err = %v", err)
	}
	identities, passkeys, err := s.Methods(ctx, web.Account)
	if err != nil || len(identities) != 1 || identities[0].Subject != sub || len(passkeys) != 1 {
		t.Fatalf("methods = %+v, %+v, %v", identities, passkeys, err)
	}

	// Linking.
	if err := s.LinkIdentity(ctx, web.Account, iss, sub); err != nil {
		t.Errorf("relink own identity: %v", err)
	}
	theirs := create(t, s, KindWeb)
	if err := s.LinkIdentity(ctx, theirs.Account, iss, sub); !errors.Is(err, ErrTaken) {
		t.Errorf("link another account's identity: err = %v", err)
	}
	if owner, err := s.IdentityAccount(ctx, iss, sub); err != nil || owner != web.Account {
		t.Errorf("identity account = %s, %v", owner, err)
	}
	if _, err := s.IdentityAccount(ctx, iss, "unknown"); !errors.Is(err, ErrNotFound) {
		t.Errorf("unknown identity: err = %v", err)
	}
	if account, err := s.PasskeyUsed(ctx, key); err != nil || account != web.Account {
		t.Errorf("passkey used: %s, %v", account, err)
	}

	// Removing, but never the last method.
	if err := s.RemovePasskey(ctx, theirs.Account, key.ID); !errors.Is(err, ErrNotFound) {
		t.Errorf("remove another account's passkey: err = %v", err)
	}
	if err := s.UnlinkIdentity(ctx, web.Account, iss, sub); err != nil {
		t.Fatal(err)
	}
	if err := s.RemovePasskey(ctx, web.Account, key.ID); !errors.Is(err, ErrLastMethod) {
		t.Errorf("remove last method: err = %v", err)
	}
	if _, passkeys, _ := s.Methods(ctx, web.Account); len(passkeys) != 1 {
		t.Error("refused removal still removed the passkey")
	}
	if err := s.UnlinkIdentity(ctx, "not-a-uuid", iss, sub); !errors.Is(err, ErrNotFound) {
		t.Errorf("unknown account: err = %v", err)
	}

	// Confirming.
	if _, err := pool.Exec(ctx, `UPDATE devices SET verified_at = now() - interval '1 hour' WHERE id = $1`, web.Device); err != nil {
		t.Fatal(err)
	}
	if err := s.Verify(ctx, web.Device); err != nil {
		t.Fatal(err)
	}
	if got, err := s.WebSession(ctx, web.Refresh); err != nil || time.Since(got.Verified) > time.Minute {
		t.Errorf("verified %v ago (%v)", time.Since(got.Verified), err)
	}

	// Deleting.
	if err := s.DeleteAccount(ctx, web.Account); err != nil {
		t.Fatal(err)
	}
	if deviceCount(t, s, web.Account) != 0 || deviceCount(t, s, theirs.Account) != 1 {
		t.Error("delete removed the wrong devices")
	}
	if _, err := s.PasskeyUsed(ctx, key); !errors.Is(err, ErrNotFound) {
		t.Errorf("passkey of a deleted account: err = %v", err)
	}
}
