package server

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/descope/virtualwebauthn"
	"github.com/go-webauthn/webauthn/webauthn"

	"github.com/rowan-vr/memuki/services/sync-server/internal/syncpb"
)

// nativeServer accepts the official app's origins for rp.ID, as main sets it up.
func nativeServer(t *testing.T, association bool) http.Handler {
	t.Helper()
	wa, err := webauthn.New(&webauthn.Config{RPID: rp.ID, RPDisplayName: rp.Name, RPOrigins: append([]string{rp.Origin}, AppOrigins(rp.ID)...)})
	if err != nil {
		t.Fatal(err)
	}
	return testServer(t, Options{Passkeys: wa, AppAssociation: association})
}

func nativeBegin(t *testing.T, h http.Handler, mode, challenge string) *syncpb.PasskeyBegin {
	t.Helper()
	return decode(t, call(t, h, "POST", "/v1/auth/passkey/begin", "", &syncpb.PasskeyBeginRequest{Mode: mode, CodeChallenge: challenge}), &syncpb.PasskeyBegin{})
}

func nativeFinish(h http.Handler, ceremony, credential string) *httptest.ResponseRecorder {
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, newRequest("POST", "/v1/auth/passkey/finish?ceremony="+ceremony, strings.NewReader(credential)))
	return rec
}

func TestNativePasskey(t *testing.T) {
	h := nativeServer(t, true)
	for path, want := range map[string]string{
		"/.well-known/apple-app-site-association": appleAppID,
		"/.well-known/assetlinks.json":            androidPackage,
	} {
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, newRequest("GET", path, nil))
		if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), want) {
			t.Errorf("%s: status %d, %s", path, rec.Code, rec.Body)
		}
	}

	// Created on Android, which reports the signing certificate as origin.
	android := rp
	android.Origin = AppOrigins(rp.ID)[1]
	auth := virtualwebauthn.NewAuthenticatorWithOptions(virtualwebauthn.AuthenticatorOptions{BackupEligible: true, BackupState: true})
	cred := virtualwebauthn.NewCredential(virtualwebauthn.KeyTypeEC2)
	verifier, challenge := pkce()
	begin := nativeBegin(t, h, modeCreate, challenge)
	parsed, err := virtualwebauthn.ParseAttestationOptions(begin.GetOptionsJson())
	if err != nil {
		t.Fatal(err)
	}
	auth.Options.UserHandle = []byte(parsed.UserID)
	rec := nativeFinish(h, begin.GetCeremony(), virtualwebauthn.CreateAttestationResponse(android, auth, cred, *parsed))
	code := decode(t, rec, &syncpb.PasskeyCode{}).GetCode()
	decode(t, codeSignIn(t, h, code, verifier), &syncpb.Session{})
	auth.AddCredential(cred)

	// Signed in on iOS, which reports the RP ID as origin; the code is only
	// for the verifier of the challenge the app began with.
	ios := rp
	ios.Origin = "https://" + rp.ID
	verifier, challenge = pkce()
	begin = nativeBegin(t, h, modeSignIn, challenge)
	assertion, err := virtualwebauthn.ParseAssertionOptions(begin.GetOptionsJson())
	if err != nil {
		t.Fatal(err)
	}
	body := virtualwebauthn.CreateAssertionResponse(ios, auth, cred, *assertion)
	code = decode(t, nativeFinish(h, begin.GetCeremony(), body), &syncpb.PasskeyCode{}).GetCode()
	if status := codeSignIn(t, h, code, "wrong").Code; status != http.StatusUnauthorized {
		t.Errorf("wrong verifier: status %d", status)
	}
	if status := nativeFinish(h, begin.GetCeremony(), body).Code; status != http.StatusBadRequest {
		t.Errorf("ceremony used twice: status %d", status)
	}

	// Another origin is refused.
	begin = nativeBegin(t, h, modeSignIn, challenge)
	assertion, _ = virtualwebauthn.ParseAssertionOptions(begin.GetOptionsJson())
	other := rp
	other.Origin = "https://evil.example"
	if status := nativeFinish(h, begin.GetCeremony(), virtualwebauthn.CreateAssertionResponse(other, auth, cred, *assertion)).Code; status != http.StatusBadRequest {
		t.Errorf("other origin: status %d", status)
	}

	for name, req := range map[string]*syncpb.PasskeyBeginRequest{
		"no challenge":  {Mode: modeSignIn},
		"unknown mode":  {Mode: "nope", CodeChallenge: challenge},
		"add no ticket": {Mode: modeAdd, CodeChallenge: challenge},
	} {
		if status := call(t, h, "POST", "/v1/auth/passkey/begin", "", req).Code; status < 400 {
			t.Errorf("%s: status %d", name, status)
		}
	}
}

func TestNativePasskeyOff(t *testing.T) {
	h := nativeServer(t, false)
	for _, path := range []string{"/.well-known/apple-app-site-association", "/v1/auth/passkey/begin"} {
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, newRequest("GET", path, nil))
		if rec.Code != http.StatusNotFound && rec.Code != http.StatusMethodNotAllowed {
			t.Errorf("%s: status %d", path, rec.Code)
		}
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, newRequest("GET", "/v1/auth/methods", nil))
	if m := decode(t, rec, &syncpb.AuthMethods{}); !m.GetPasskeys() || m.GetNativePasskeys() || m.GetPasskeyRpId() != rp.ID {
		t.Errorf("methods = %v", m)
	}
}
