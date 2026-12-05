package server

import (
	"context"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/rowan-vr/memuki/services/sync-server/internal/oidc"
	"github.com/rowan-vr/memuki/services/sync-server/internal/oidc/oidctest"
)

func fakeProvider(t *testing.T) (*oidctest.Provider, *oidc.Provider) {
	t.Helper()
	fake := oidctest.New(t, "client", "user-1")
	path := filepath.Join(t.TempDir(), "providers.json")
	json := `{"oidc": [{"name": "Test", "issuer": "` + fake.URL + `", "client_id": "client"}]}`
	if err := os.WriteFile(path, []byte(json), 0o600); err != nil {
		t.Fatal(err)
	}
	providers, err := oidc.Load(context.Background(), path, "https://sync.example.org")
	if err != nil {
		t.Fatal(err)
	}
	return fake, providers[0]
}

// beginSignIn starts a sign-in and returns the start cookie and the state the
// provider would send back.
func beginSignIn(t *testing.T, b *browser) (*http.Cookie, url.Values) {
	t.Helper()
	rec := b.do("GET", "/account/oidc/test")
	if rec.Code != http.StatusSeeOther {
		t.Fatalf("begin: status %d", rec.Code)
	}
	loc, err := url.Parse(rec.Header().Get("Location"))
	if err != nil {
		t.Fatal(err)
	}
	for _, c := range rec.Result().Cookies() {
		if c.Name == startCookie {
			if !c.HttpOnly || !c.Secure || c.SameSite != http.SameSiteLaxMode || c.Path != "/account/oidc" {
				t.Errorf("start cookie = %+v", c)
			}
			return c, loc.Query()
		}
	}
	t.Fatal("no start cookie")
	return nil, nil
}

func callback(b *browser, start *http.Cookie, query string) int {
	b.t.Helper()
	cookie := ""
	if start != nil {
		cookie = start.Name + "=" + start.Value
	}
	return b.do("GET", oidc.CallbackPath+"?"+query, "Cookie", cookie).Code
}

func TestOIDCSignIn(t *testing.T) {
	fake, p := fakeProvider(t)
	b := &browser{t: t, h: testServer(t, Options{Providers: []*oidc.Provider{p}})}
	if body := b.do("GET", "/account").Body.String(); !strings.Contains(body, `href="/account/oidc/test"`) {
		t.Fatalf("no provider button: %s", body)
	}

	start, q := beginSignIn(t, b)
	fake.SetClaim("nonce", q.Get("nonce"))
	rec := b.do("GET", oidc.CallbackPath+"?code=c&state="+q.Get("state"), "Cookie", start.Name+"="+start.Value)
	if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), `url=/account`) || b.cookie == nil {
		t.Fatalf("callback: status %d, cookie %v: %s", rec.Code, b.cookie, rec.Body)
	}
	if body := b.do("GET", "/account").Body.String(); !strings.Contains(body, "This browser") {
		t.Errorf("not signed in after the callback: %s", body)
	}
}

func TestOIDCCallbackRejects(t *testing.T) {
	fake, p := fakeProvider(t)
	h := testServer(t, Options{Providers: []*oidc.Provider{p}})

	b := &browser{t: t, h: h}
	if code := b.do("GET", "/account/oidc/unknown").Code; code != http.StatusNotFound {
		t.Errorf("unknown provider: status %d", code)
	}

	start, q := beginSignIn(t, b)
	fake.SetClaim("nonce", q.Get("nonce"))
	for name, tc := range map[string]struct {
		start *http.Cookie
		query string
	}{
		"no start cookie": {nil, "code=c&state=" + q.Get("state")},
		"wrong state":     {start, "code=c&state=other"},
		"cancelled":       {start, "error=access_denied&state=" + q.Get("state")},
	} {
		if code := callback(b, tc.start, tc.query); code != http.StatusBadRequest || b.cookie != nil {
			t.Errorf("%s: status %d, signed in %v", name, code, b.cookie != nil)
		}
	}

	fake.SetClaim("nonce", "other")
	if code := callback(b, start, "code=c&state="+q.Get("state")); code != http.StatusBadRequest || b.cookie != nil {
		t.Errorf("bad ID token: status %d, signed in %v", code, b.cookie != nil)
	}
}
