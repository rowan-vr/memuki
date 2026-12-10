package oidc

import (
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/x509"
	"encoding/pem"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/golang-jwt/jwt/v5"

	"github.com/rowan-vr/memuki/services/sync-server/internal/oidc/oidctest"
)

func writeConfig(t *testing.T, json string) string {
	t.Helper()
	path := filepath.Join(t.TempDir(), "providers.json")
	if err := os.WriteFile(path, []byte(json), 0o600); err != nil {
		t.Fatal(err)
	}
	return path
}

func load(t *testing.T, fake *oidctest.Provider) *Provider {
	t.Helper()
	path := writeConfig(t, `{"oidc": [{"name": "My IdP", "issuer": "`+fake.URL+`", "client_id": "`+fake.ClientID+`", "client_secret": "s"}]}`)
	providers, err := Load(context.Background(), path, "https://sync.example.org/")
	if err != nil {
		t.Fatal(err)
	}
	if len(providers) != 1 {
		t.Fatalf("%d providers", len(providers))
	}
	return providers[0]
}

func TestLoadWithoutFile(t *testing.T) {
	for _, path := range []string{"", filepath.Join(t.TempDir(), "missing.json")} {
		if providers, err := Load(context.Background(), path, ""); providers != nil || err != nil {
			t.Errorf("Load(%q) = %v, %v", path, providers, err)
		}
	}
}

func TestLoadIgnoresUnknownFields(t *testing.T) {
	fake := oidctest.New(t, "client", "subject")
	providers, err := Load(context.Background(), writeConfig(t, `{"gogle": {}, "oidc": [{"name": "IdP", "issuer": "`+fake.URL+`", "client_id": "client", "newer": "x"}]}`), "https://x")
	if err != nil || len(providers) != 1 || providers[0].oauth.ClientID != "client" {
		t.Errorf("providers = %v, err = %v", providers, err)
	}
	if _, err := Load(context.Background(), writeConfig(t, `{"oidc": "nope", "gogle": {}}`), "https://x"); err == nil {
		t.Error("a wrong type after an unknown field was accepted")
	}
}

func TestLoadRejectsBadConfig(t *testing.T) {
	fake := oidctest.New(t, "client", "subject")
	generic := `{"name": "IdP", "issuer": "` + fake.URL + `", "client_id": "client"}`
	for name, tc := range map[string]struct{ json, publicURL, want string }{
		"no public URL":       {`{"oidc": [` + generic + `]}`, "", "MEMUKI_PUBLIC_URL"},
		"no issuer":           {`{"oidc": [{"name": "IdP", "client_id": "c"}]}`, "https://x", "name and an issuer"},
		"no client ID":        {`{"oidc": [{"name": "IdP", "issuer": "` + fake.URL + `"}]}`, "https://x", "client_id"},
		"same name twice":     {`{"oidc": [` + generic + `, ` + generic + `]}`, "https://x", "two providers"},
		"discovery fails":     {`{"oidc": [{"name": "IdP", "issuer": "` + fake.URL + `/nope", "client_id": "c"}]}`, "https://x", "discover"},
		"Apple key missing":   {`{"apple": {"client_id": "c", "team_id": "t", "key_id": "k", "key_file": "/nonexistent.p8"}}`, "https://x", "key_file"},
		"Apple key not a PEM": {`{"apple": {"client_id": "c", "team_id": "t", "key_id": "k", "key_file": "` + writeConfig(t, "nope") + `"}}`, "https://x", "key_file"},
	} {
		_, err := Load(context.Background(), writeConfig(t, tc.json), tc.publicURL)
		if err == nil || !strings.Contains(err.Error(), tc.want) {
			t.Errorf("%s: err = %v, want it to mention %q", name, err, tc.want)
		}
	}
}

func TestSignIn(t *testing.T) {
	fake := oidctest.New(t, "client", "user-1")
	p := load(t, fake)
	if p.ID != "my-idp" || p.Name != "My IdP" {
		t.Errorf("provider %q named %q", p.ID, p.Name)
	}

	authURL, start := p.Begin("")
	u, err := url.Parse(authURL)
	if err != nil {
		t.Fatal(err)
	}
	q := u.Query()
	if !strings.HasPrefix(authURL, fake.URL+"/authorize?") || q.Get("state") != start.State || q.Get("nonce") != start.Nonce ||
		q.Get("code_challenge_method") != "S256" || q.Get("redirect_uri") != "https://sync.example.org"+CallbackPath ||
		q.Get("scope") != "openid" {
		t.Errorf("sign-in URL = %s", authURL)
	}

	fake.SetClaim("nonce", start.Nonce)
	identity, err := p.Finish(context.Background(), "code", start)
	if err != nil {
		t.Fatal(err)
	}
	if identity != (Identity{Issuer: fake.URL, Subject: "user-1"}) {
		t.Errorf("identity = %+v", identity)
	}
	if fake.Verifier() != start.Verifier {
		t.Error("PKCE verifier not sent with the code")
	}
}

func TestFinishRejectsBadTokens(t *testing.T) {
	for name, breakIt := range map[string]func(*oidctest.Provider){
		"wrong nonce":    func(f *oidctest.Provider) { f.SetClaim("nonce", "other") },
		"wrong audience": func(f *oidctest.Provider) { f.SetClaim("aud", "someone-else") },
		"wrong issuer":   func(f *oidctest.Provider) { f.SetClaim("iss", "https://evil.example") },
		"expired":        func(f *oidctest.Provider) { f.SetClaim("exp", 1) },
		"no subject":     func(f *oidctest.Provider) { f.SetClaim("sub", "") },
		"no ID token":    func(f *oidctest.Provider) { f.OmitIDToken() },
	} {
		fake := oidctest.New(t, "client", "user-1")
		p := load(t, fake)
		_, start := p.Begin("")
		fake.SetClaim("nonce", start.Nonce)
		breakIt(fake)
		if _, err := p.Finish(context.Background(), "code", start); err == nil {
			t.Errorf("%s: accepted", name)
		}
	}
}

func TestMicrosoftIssuer(t *testing.T) {
	const tenant = "9188040d-6c67-4c5b-b112-36a304b66dad"
	iss := "https://login.microsoftonline.com/" + tenant + "/v2.0"
	for name, tc := range map[string]struct {
		iss, tid string
		ok       bool
	}{
		"own tenant":   {iss, tenant, true},
		"other tenant": {iss, "72f988bf-86f1-41af-91ab-2d7cd011db47", false},
		"common":       {"https://login.microsoftonline.com/common/v2.0", "common", false},
		"other host":   {"https://evil.example/" + tenant + "/v2.0", tenant, false},
	} {
		if got := microsoftIssuerOK(tc.iss, map[string]any{"tid": tc.tid}); got != tc.ok {
			t.Errorf("%s: %v, want %v", name, got, tc.ok)
		}
	}

	// Finish applies the check in place of the usual fixed issuer.
	fake := oidctest.New(t, "client", "user-1")
	p := load(t, fake)
	p.checkIssuer = microsoftIssuerOK
	_, start := p.Begin("")
	fake.SetClaim("nonce", start.Nonce)
	if _, err := p.Finish(context.Background(), "code", start); err == nil || !strings.Contains(err.Error(), "unexpected issuer") {
		t.Errorf("non-Microsoft issuer: err = %v", err)
	}
}

func TestMobileClients(t *testing.T) {
	fake := oidctest.New(t, "web", "user-1")
	googleIssuer, appleIssuer = fake.URL, fake.URL
	t.Cleanup(func() { googleIssuer, appleIssuer = "https://accounts.google.com", "https://appleid.apple.com" })
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	der, _ := x509.MarshalECPrivateKey(key)
	keyFile := writeConfig(t, string(pem.EncodeToMemory(&pem.Block{Type: "EC PRIVATE KEY", Bytes: der})))

	load := func(json string) map[string]*Provider {
		t.Helper()
		providers, err := Load(context.Background(), writeConfig(t, json), "https://x")
		if err != nil {
			t.Fatal(err)
		}
		byID := map[string]*Provider{}
		for _, p := range providers {
			byID[p.ID] = p
		}
		return byID
	}
	got := load(`{"google": {"client_id": "web", "ios_client_id": "ios", "android_client_id": "android"},
		"apple": {"client_id": "net.example.auth", "team_id": "T", "key_id": "K", "key_file": "` + keyFile + `", "bundle_id": "net.example"}}`)
	// Android's tokens are for the web client, so that is what the app asks for.
	if g := got["google"]; g.IOSClientID != "ios" || g.AndroidClientID != "web" {
		t.Errorf("google: iOS %q, Android %q", g.IOSClientID, g.AndroidClientID)
	}
	if !got["apple"].IOSNative {
		t.Error("apple: not native on iOS with a bundle ID")
	}
	got = load(`{"google": {"client_id": "web"}, "apple": {"client_id": "net.example.auth", "team_id": "T", "key_id": "K", "key_file": "` + keyFile + `"}}`)
	if g := got["google"]; g.IOSClientID != "" || g.AndroidClientID != "" || got["apple"].IOSNative {
		t.Errorf("without mobile clients: %+v, apple native %v", g, got["apple"].IOSNative)
	}
}

func TestAppleSecret(t *testing.T) {
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	now := time.Now()
	secret, err := appleSecret(&appleConfig{ClientID: "net.example.auth", TeamID: "TEAM", KeyID: "KEY"}, key, now)
	if err != nil {
		t.Fatal(err)
	}
	var claims jwt.RegisteredClaims
	token, err := jwt.ParseWithClaims(secret, &claims, func(*jwt.Token) (any, error) { return &key.PublicKey, nil },
		jwt.WithValidMethods([]string{"ES256"}), jwt.WithAudience("https://appleid.apple.com"),
		jwt.WithIssuer("TEAM"), jwt.WithSubject("net.example.auth"))
	if err != nil {
		t.Fatal(err)
	}
	if token.Header["kid"] != "KEY" || claims.ExpiresAt.Sub(now) > 6*time.Minute {
		t.Errorf("header %v, claims %+v", token.Header, claims)
	}
}

func TestIssues(t *testing.T) {
	fake := oidctest.New(t, "client", "user-1")
	p := load(t, fake)
	if !p.Issues(fake.URL) || p.Issues("https://other.example") {
		t.Error("generic provider matches the wrong issuers")
	}
	p.checkIssuer = microsoftIssuerOK
	if !p.Issues("https://login.microsoftonline.com/9188040d-6c67-4c5b-b112-36a304b66dad/v2.0") || p.Issues(fake.URL) {
		t.Error("Microsoft matches the wrong issuers")
	}
}

func TestVerifyApp(t *testing.T) {
	fake := oidctest.New(t, "web", "user-1")
	path := writeConfig(t, `{"oidc": [{"name": "IdP", "issuer": "`+fake.URL+`", "client_id": "web", "desktop_client_id": "desktop"}]}`)
	providers, err := Load(context.Background(), path, "https://x")
	if err != nil {
		t.Fatal(err)
	}
	p := providers[0]
	if !p.Native() || p.DesktopClientID != "desktop" || p.Issuer() != fake.URL {
		t.Errorf("Native() = %v, desktop client %q, issuer %q", p.Native(), p.DesktopClientID, p.Issuer())
	}
	identity, nonce, err := p.VerifyApp(context.Background(), fake.IDToken(jwt.MapClaims{"aud": "desktop", "nonce": "n"}))
	if err != nil || nonce != "n" || identity != (Identity{Issuer: fake.URL, Subject: "user-1"}) {
		t.Errorf("desktop token: %+v, %q, %v", identity, nonce, err)
	}
	// Only Google's Android sign-in issues app tokens for the web client.
	for name, aud := range map[string]any{"web client": "web", "other client": "other", "no audience": []string{}} {
		if _, _, err := p.VerifyApp(context.Background(), fake.IDToken(jwt.MapClaims{"aud": aud})); err == nil {
			t.Errorf("%s: accepted", name)
		}
	}

	web := load(t, fake)
	if web.Native() {
		t.Error("Native() without a desktop client")
	}
	if _, _, err := web.VerifyApp(context.Background(), fake.IDToken(nil)); err == nil || !strings.Contains(err.Error(), "no app client") {
		t.Errorf("no app clients: err = %v", err)
	}
}
