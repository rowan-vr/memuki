package server

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/descope/virtualwebauthn"
	"github.com/go-webauthn/webauthn/webauthn"
)

var rp = virtualwebauthn.RelyingParty{Name: "Memuki", ID: "example.org", Origin: "https://sync.example.org"}

func passkeyServer(t *testing.T) http.Handler {
	t.Helper()
	return testServer(t, Options{Passkeys: relyingParty(t)})
}

func relyingParty(t *testing.T) *webauthn.WebAuthn {
	t.Helper()
	wa, err := webauthn.New(&webauthn.Config{RPID: rp.ID, RPDisplayName: rp.Name, RPOrigins: []string{rp.Origin}})
	if err != nil {
		t.Fatal(err)
	}
	return wa
}

// ceremony runs a passkey begin and returns its options and cookie.
func ceremony(b *browser, kind string) (string, *http.Cookie) {
	b.t.Helper()
	rec := b.do("POST", "/account/passkey/"+kind+"/begin")
	if rec.Code != http.StatusOK {
		b.t.Fatalf("%s begin: status %d", kind, rec.Code)
	}
	for _, c := range rec.Result().Cookies() {
		if c.Name == passkeyCookie {
			return rec.Body.String(), c
		}
	}
	b.t.Fatalf("%s begin: no ceremony cookie", kind)
	return "", nil
}

func finish(b *browser, kind, body string, c *http.Cookie) *httptest.ResponseRecorder {
	b.t.Helper()
	req := httptest.NewRequest("POST", "/account/passkey/"+kind+"/finish", strings.NewReader(body))
	if c != nil {
		req.AddCookie(c)
	}
	return b.send(req)
}

// register creates an account with a new passkey on auth.
func register(b *browser, auth *virtualwebauthn.Authenticator, cred virtualwebauthn.Credential) *httptest.ResponseRecorder {
	b.t.Helper()
	return registerAs(b, "register", auth, cred)
}

// registerAs runs a registration ceremony: "register" (new account) or "add".
func registerAs(b *browser, kind string, auth *virtualwebauthn.Authenticator, cred virtualwebauthn.Credential) *httptest.ResponseRecorder {
	b.t.Helper()
	options, c := ceremony(b, kind)
	parsed, err := virtualwebauthn.ParseAttestationOptions(options)
	if err != nil {
		b.t.Fatal(err)
	}
	auth.Options.UserHandle = []byte(parsed.UserID)
	return finish(b, kind, virtualwebauthn.CreateAttestationResponse(rp, *auth, cred, *parsed), c)
}

func login(b *browser, auth virtualwebauthn.Authenticator, cred virtualwebauthn.Credential) *httptest.ResponseRecorder {
	b.t.Helper()
	return loginAs(b, "login", auth, cred)
}

// loginAs runs a sign-in ceremony: "login" or "confirm".
func loginAs(b *browser, kind string, auth virtualwebauthn.Authenticator, cred virtualwebauthn.Credential) *httptest.ResponseRecorder {
	b.t.Helper()
	options, c := ceremony(b, kind)
	parsed, err := virtualwebauthn.ParseAssertionOptions(options)
	if err != nil {
		b.t.Fatal(err)
	}
	return finish(b, kind, virtualwebauthn.CreateAssertionResponse(rp, auth, cred, *parsed), c)
}

func TestPasskeyCreateAccountAndSignIn(t *testing.T) {
	h := passkeyServer(t)
	auth := virtualwebauthn.NewAuthenticatorWithOptions(virtualwebauthn.AuthenticatorOptions{BackupEligible: true, BackupState: true})
	cred := virtualwebauthn.NewCredential(virtualwebauthn.KeyTypeEC2)

	first := &browser{t: t, h: h}
	if body := first.do("GET", "/account").Body.String(); !strings.Contains(body, `data-passkey="register"`) {
		t.Fatalf("no passkey buttons: %s", body)
	}
	if rec := register(first, &auth, cred); rec.Code != http.StatusNoContent || first.cookie == nil {
		t.Fatalf("register: status %d: %s", rec.Code, rec.Body)
	}

	second := &browser{t: t, h: h}
	cred.Counter = 5
	if rec := login(second, auth, cred); rec.Code != http.StatusNoContent || second.cookie == nil {
		t.Fatalf("sign in: status %d: %s", rec.Code, rec.Body)
	}
	if n := strings.Count(second.do("GET", "/account").Body.String(), `class="device-name">Browser`); n != 2 {
		t.Errorf("signed in to an account with %d devices, want the first browser's account (2)", n)
	}

	// A counter that goes backwards means a copied passkey.
	third := &browser{t: t, h: h}
	cred.Counter = 3
	if rec := login(third, auth, cred); rec.Code != http.StatusBadRequest || third.cookie != nil {
		t.Errorf("counter went backwards: status %d", rec.Code)
	}

	// Registering the same passkey again is refused.
	if rec := register(&browser{t: t, h: h}, &auth, cred); rec.Code != http.StatusBadRequest ||
		!strings.Contains(rec.Body.String(), "already registered") {
		t.Errorf("same passkey twice: status %d: %s", rec.Code, rec.Body)
	}
}

func TestPasskeyRejects(t *testing.T) {
	h := passkeyServer(t)
	b := &browser{t: t, h: h}
	auth := virtualwebauthn.NewAuthenticator()
	cred := virtualwebauthn.NewCredential(virtualwebauthn.KeyTypeEC2)

	if rec := finish(b, "login", "{}", nil); rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), "expired") {
		t.Errorf("finish without begin: status %d: %s", rec.Code, rec.Body)
	}

	// A ceremony can be finished once.
	options, c := ceremony(b, "register")
	parsed, err := virtualwebauthn.ParseAttestationOptions(options)
	if err != nil {
		t.Fatal(err)
	}
	auth.Options.UserHandle = []byte(parsed.UserID)
	response := virtualwebauthn.CreateAttestationResponse(rp, auth, cred, *parsed)
	finish(b, "register", response, c)
	b.cookie = nil
	if rec := finish(b, "register", response, c); rec.Code != http.StatusBadRequest || b.cookie != nil {
		t.Errorf("replayed registration: status %d", rec.Code)
	}

	unknown := virtualwebauthn.NewAuthenticatorWithOptions(virtualwebauthn.AuthenticatorOptions{UserHandle: []byte("0123456789abcdef")})
	if rec := login(b, unknown, virtualwebauthn.NewCredential(virtualwebauthn.KeyTypeEC2)); rec.Code != http.StatusBadRequest || b.cookie != nil {
		t.Errorf("unregistered passkey: status %d", rec.Code)
	}

	unverified := virtualwebauthn.NewAuthenticatorWithOptions(virtualwebauthn.AuthenticatorOptions{UserNotVerified: true})
	if rec := register(b, &unverified, virtualwebauthn.NewCredential(virtualwebauthn.KeyTypeEC2)); rec.Code != http.StatusBadRequest || b.cookie != nil {
		t.Errorf("registration without user verification: status %d", rec.Code)
	}
}

func TestPasskeysOff(t *testing.T) {
	b := &browser{t: t, h: testServer(t, Options{DevSignIn: true})}
	if strings.Contains(b.do("GET", "/account").Body.String(), "data-passkey") {
		t.Error("passkey buttons shown with passkeys off")
	}
	if code := b.do("POST", "/account/passkey/login/begin").Code; code != http.StatusNotFound {
		t.Errorf("begin with passkeys off: status %d", code)
	}
}
