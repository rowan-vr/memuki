package server

import (
	"context"
	"crypto/rand"
	"encoding/base64"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"

	"github.com/descope/virtualwebauthn"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/rowan-vr/memuki/services/sync-server/internal/auth"
	"github.com/rowan-vr/memuki/services/sync-server/internal/oidc"
	"github.com/rowan-vr/memuki/services/sync-server/internal/oidc/oidctest"
)

// age makes the browser's last sign-in or confirmation too old to change the
// account.
func age(t *testing.T, pool *pgxpool.Pool, b *browser) {
	t.Helper()
	if _, err := pool.Exec(context.Background(), `UPDATE devices SET verified_at = now() - interval '11 minutes'
		WHERE id = (SELECT device_id FROM refresh_tokens WHERE hash = $1)`, auth.HashToken(b.cookie.Value)); err != nil {
		t.Fatal(err)
	}
}

// oidcAs runs a sign-in with the fake provider as subject, for an intent ("",
// "link", or "confirm"). It returns where the browser ends up.
func oidcAs(b *browser, fake *oidctest.Provider, intent, subject string) string {
	b.t.Helper()
	rec := b.do("GET", "/account/oidc/test?intent="+intent)
	loc, _ := url.Parse(rec.Header().Get("Location"))
	if !strings.HasPrefix(loc.String(), fake.URL) {
		return loc.String()
	}
	var start *http.Cookie
	for _, c := range rec.Result().Cookies() {
		if c.Name == startCookie {
			start = c
		}
	}
	fake.SetClaim("nonce", loc.Query().Get("nonce"))
	fake.SetClaim("sub", subject)
	rec = b.do("GET", oidc.CallbackPath+"?code=c&state="+loc.Query().Get("state"), "Cookie", start.Name+"="+start.Value)
	if intent == "" {
		return "signed in"
	}
	for _, c := range rec.Result().Cookies() {
		if c.Name == pendingCookie {
			return b.do("GET", "/account/oidc/finish", "Cookie", c.Name+"="+c.Value).Header().Get("Location")
		}
	}
	b.t.Fatalf("%s: no pending identity: %d %s", intent, rec.Code, rec.Body)
	return ""
}

func post(b *browser, path string, form url.Values) *httptest.ResponseRecorder {
	b.t.Helper()
	req := httptest.NewRequest("POST", path, strings.NewReader(form.Encode()))
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	return b.send(req)
}

func removeIdentity(b *browser, issuer, subject string) string {
	b.t.Helper()
	return post(b, "/account/methods/remove", url.Values{"kind": {"identity"}, "issuer": {issuer}, "subject": {subject}}).Header().Get("Location")
}

func TestLinkRemoveConfirmAndDelete(t *testing.T) {
	fake, p := fakeProvider(t)
	h, pool := testServerPool(t, Options{Providers: []*oidc.Provider{p}})
	b := &browser{t: t, h: h}
	first, second, other := rand.Text(), rand.Text(), rand.Text()

	oidcAs(b, fake, "", first)
	if body := b.do("GET", "/account").Body.String(); !strings.Contains(body, "Remove</button>") || !strings.Contains(body, "Add Test") {
		t.Fatalf("freshly signed in, but no way to change methods: %s", body)
	}
	if got := removeIdentity(b, fake.URL, first); got != "/account?notice=last" {
		t.Errorf("remove only method: %s", got)
	}
	if got := oidcAs(b, fake, "link", second); got != "/account?notice=linked" {
		t.Fatalf("link: %s", got)
	}
	if n := strings.Count(b.do("GET", "/account").Body.String(), `device-name">Test`); n != 2 {
		t.Errorf("%d linked identities, want 2", n)
	}
	if got := removeIdentity(b, fake.URL, first); got != "/account?notice=removed" {
		t.Errorf("remove: %s", got)
	}

	// Another account's identity can't be linked or confirm this account.
	theirs := &browser{t: t, h: h}
	oidcAs(theirs, fake, "", other)
	if got := oidcAs(theirs, fake, "link", second); got != "/account?notice=taken" {
		t.Errorf("link another account's identity: %s", got)
	}

	age(t, pool, b)
	body := b.do("GET", "/account").Body.String()
	if strings.Contains(body, "Remove</button>") || !strings.Contains(body, "Confirm with Test") {
		t.Errorf("stale session still offers changes: %s", body)
	}
	for name, got := range map[string]string{
		"remove": removeIdentity(b, fake.URL, second),
		"delete": b.do("GET", "/account/delete").Header().Get("Location"),
		"link":   oidcAs(b, fake, "link", rand.Text()),
	} {
		if got != "/account?notice=confirm-first" && got != "/account" {
			t.Errorf("%s with a stale session: %s", name, got)
		}
	}
	if got := oidcAs(b, fake, "confirm", other); got != "/account?notice=not-yours" {
		t.Errorf("confirm with another account's identity: %s", got)
	}
	if got := b.do("GET", "/account/oidc/finish").Header().Get("Location"); got != "/account" {
		t.Errorf("finish without a pending identity: %s", got)
	}
	if got := oidcAs(b, fake, "confirm", second); got != "/account?notice=confirmed" {
		t.Fatalf("confirm: %s", got)
	}

	if code := b.do("GET", "/account/delete").Code; code != http.StatusOK {
		t.Fatalf("delete page: status %d", code)
	}
	if rec := post(b, "/account/delete", nil); !strings.Contains(rec.Body.String(), "has been deleted") || b.cookie != nil {
		t.Fatalf("delete: %s", rec.Body)
	}
	oidcAs(b, fake, "", second)
	if n := strings.Count(b.do("GET", "/account").Body.String(), `device-name">Browser`); n != 1 {
		t.Errorf("signing in after deletion found %d browsers, want a new account", n)
	}
}

func TestPasskeyAddAndConfirm(t *testing.T) {
	h, pool := testServerPool(t, Options{Passkeys: relyingParty(t), DevSignIn: true})
	b := &browser{t: t, h: h}
	b.do("POST", "/account/dev-signin")
	auth := virtualwebauthn.NewAuthenticator()
	cred := virtualwebauthn.NewCredential(virtualwebauthn.KeyTypeEC2)

	if rec := b.do("POST", "/account/passkey/confirm/begin"); rec.Code != http.StatusBadRequest {
		t.Errorf("confirm without passkeys: status %d", rec.Code)
	}
	if rec := registerAs(b, "add", &auth, cred); rec.Code != http.StatusNoContent {
		t.Fatalf("add: status %d: %s", rec.Code, rec.Body)
	}
	if !strings.Contains(b.do("GET", "/account").Body.String(), `device-name">Passkey`) {
		t.Error("added passkey not listed")
	}
	if rec := (&browser{t: t, h: h}).do("POST", "/account/passkey/add/begin"); rec.Code != http.StatusBadRequest {
		t.Errorf("add while signed out: status %d", rec.Code)
	}

	age(t, pool, b)
	if rec := b.do("POST", "/account/passkey/add/begin"); rec.Code != http.StatusBadRequest ||
		!strings.Contains(rec.Body.String(), "confirm") {
		t.Errorf("add with a stale session: status %d: %s", rec.Code, rec.Body)
	}
	stranger := virtualwebauthn.NewAuthenticatorWithOptions(virtualwebauthn.AuthenticatorOptions{UserHandle: auth.Options.UserHandle})
	if rec := loginAs(b, "confirm", stranger, virtualwebauthn.NewCredential(virtualwebauthn.KeyTypeEC2)); rec.Code != http.StatusBadRequest {
		t.Errorf("confirm with a passkey of no account: status %d", rec.Code)
	}
	if rec := loginAs(b, "confirm", auth, cred); rec.Code != http.StatusNoContent {
		t.Fatalf("confirm: status %d: %s", rec.Code, rec.Body)
	}
	if !strings.Contains(b.do("GET", "/account").Body.String(), "Remove</button>") {
		t.Error("confirmed, but no way to change methods")
	}
}

func TestRemoveRequests(t *testing.T) {
	fake, p := fakeProvider(t)
	h, pool := testServerPool(t, Options{Providers: []*oidc.Provider{p}, Passkeys: relyingParty(t)})
	b := &browser{t: t, h: h}
	sub := rand.Text()
	oidcAs(b, fake, "", sub)
	auth := virtualwebauthn.NewAuthenticator()
	first, second := virtualwebauthn.NewCredential(virtualwebauthn.KeyTypeEC2), virtualwebauthn.NewCredential(virtualwebauthn.KeyTypeEC2)
	registerAs(b, "add", &auth, first)
	if rec := registerAs(b, "add", &auth, second); rec.Code != http.StatusNoContent { // excludes the first
		t.Fatalf("second passkey: status %d: %s", rec.Code, rec.Body)
	}
	if rec := registerAs(b, "add", &auth, first); !strings.Contains(rec.Body.String(), "already registered") {
		t.Errorf("same passkey again: status %d: %s", rec.Code, rec.Body)
	}

	passkeyID := func(cred virtualwebauthn.Credential) string { return base64.RawURLEncoding.EncodeToString(cred.ID) }
	for name, tc := range map[string]struct {
		form url.Values
		want string
	}{
		"passkey":         {url.Values{"kind": {"passkey"}, "id": {passkeyID(first)}}, "/account?notice=removed"},
		"bad passkey ID":  {url.Values{"kind": {"passkey"}, "id": {"!"}}, "/account"},
		"unknown kind":    {url.Values{"kind": {"email"}}, "/account"},
		"unknown subject": {url.Values{"kind": {"identity"}, "issuer": {fake.URL}, "subject": {"nobody"}}, "/account"},
	} {
		if got := post(b, "/account/methods/remove", tc.form).Header().Get("Location"); got != tc.want {
			t.Errorf("%s: %s, want %s", name, got, tc.want)
		}
	}
	if got := post(&browser{t: t, h: h}, "/account/methods/remove", url.Values{"kind": {"passkey"}}).Header().Get("Location"); got != "/account" {
		t.Errorf("signed out: %s", got)
	}

	age(t, pool, b)
	if got := post(b, "/account/delete", nil).Header().Get("Location"); got != "/account?notice=confirm-first" {
		t.Errorf("delete with a stale session: %s", got)
	}
	if code := b.do("POST", "/account/passkey/add/begin").Code; code != http.StatusBadRequest {
		t.Errorf("add with a stale session: status %d", code)
	}
}

func TestPasskeyCeremonyMismatches(t *testing.T) {
	h, _ := testServerPool(t, Options{Passkeys: relyingParty(t), DevSignIn: true})
	mine, theirs := &browser{t: t, h: h}, &browser{t: t, h: h}
	mine.do("POST", "/account/dev-signin")
	theirs.do("POST", "/account/dev-signin")

	// A ceremony begun for one account can't add a passkey to another.
	_, c := ceremony(mine, "add")
	if rec := finish(theirs, "add", "{}", c); !strings.Contains(rec.Body.String(), "too long") {
		t.Errorf("another account's ceremony: status %d: %s", rec.Code, rec.Body)
	}
	_, c = ceremony(mine, "add")
	if rec := finish(mine, "add", "{}", c); !strings.Contains(rec.Body.String(), "didn't work") {
		t.Errorf("malformed response: status %d: %s", rec.Code, rec.Body)
	}
	if rec := finish(mine, "add", "{}", nil); !strings.Contains(rec.Body.String(), "expired") {
		t.Errorf("add without begin: status %d: %s", rec.Code, rec.Body)
	}

	// Confirming, and the counter check.
	auth := virtualwebauthn.NewAuthenticator()
	cred := virtualwebauthn.NewCredential(virtualwebauthn.KeyTypeEC2)
	registerAs(mine, "add", &auth, cred)
	cred.Counter = 5
	if rec := loginAs(mine, "confirm", auth, cred); rec.Code != http.StatusNoContent {
		t.Fatalf("confirm: status %d: %s", rec.Code, rec.Body)
	}
	cred.Counter = 3
	if rec := loginAs(mine, "confirm", auth, cred); rec.Code != http.StatusBadRequest {
		t.Errorf("counter went backwards: status %d", rec.Code)
	}
	if rec := finish(mine, "confirm", "{}", nil); !strings.Contains(rec.Body.String(), "expired") {
		t.Errorf("confirm without begin: status %d: %s", rec.Code, rec.Body)
	}
	signedOut := &browser{t: t, h: h}
	for _, path := range []string{"/account/passkey/confirm/begin", "/account/passkey/confirm/finish", "/account/passkey/add/finish"} {
		if rec := signedOut.do("POST", path); !strings.Contains(rec.Body.String(), "signed out") {
			t.Errorf("%s signed out: status %d: %s", path, rec.Code, rec.Body)
		}
	}

	// A user handle that isn't an account ID finds no account.
	stranger := virtualwebauthn.NewAuthenticatorWithOptions(virtualwebauthn.AuthenticatorOptions{UserHandle: []byte("short")})
	if rec := login(&browser{t: t, h: h}, stranger, cred); rec.Code != http.StatusBadRequest {
		t.Errorf("odd user handle: status %d", rec.Code)
	}
}

func TestAccountChangesWhenTheDatabaseFails(t *testing.T) {
	h, pool := testServerPool(t, Options{Passkeys: relyingParty(t), DevSignIn: true})
	b := &browser{t: t, h: h}
	b.do("POST", "/account/dev-signin")
	pool.Close()
	for _, path := range []string{"/account/methods/remove", "/account/passkey/add/begin", "/account/passkey/confirm/begin"} {
		if code := b.do("POST", path).Code; code != http.StatusInternalServerError {
			t.Errorf("%s: status %d, want 500", path, code)
		}
	}
}
