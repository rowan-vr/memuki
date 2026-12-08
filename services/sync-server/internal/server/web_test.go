package server

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

// browser keeps the account page's session cookie between requests.
type browser struct {
	t      *testing.T
	h      http.Handler
	cookie *http.Cookie
}

func (b *browser) do(method, path string, header ...string) *httptest.ResponseRecorder {
	b.t.Helper()
	req := httptest.NewRequest(method, path, nil)
	for i := 0; i+1 < len(header); i += 2 {
		req.Header.Set(header[i], header[i+1])
	}
	return b.send(req)
}

// send makes a request with the session cookie and keeps the one it gets back.
func (b *browser) send(req *http.Request) *httptest.ResponseRecorder {
	b.t.Helper()
	if b.cookie != nil {
		req.AddCookie(b.cookie)
	}
	rec := httptest.NewRecorder()
	b.h.ServeHTTP(rec, req)
	for _, c := range rec.Result().Cookies() {
		if c.Name == sessionCookie {
			b.cookie = c
			if c.MaxAge < 0 {
				b.cookie = nil
			}
		}
	}
	return rec
}

func TestAccountPageSignInAndOut(t *testing.T) {
	b := &browser{t: t, h: testServer(t, Options{DevSignIn: true})}

	page := b.do("GET", "/account")
	if !strings.Contains(page.Body.String(), "Create a test account") {
		t.Fatalf("sign-in page: %s", page.Body)
	}
	if csp := page.Header().Get("Content-Security-Policy"); !strings.Contains(csp, "default-src 'none'") {
		t.Errorf("CSP = %q", csp)
	}

	if rec := b.do("POST", "/account/dev-signin", "Sec-Fetch-Site", "same-origin"); rec.Code != http.StatusSeeOther || b.cookie == nil {
		t.Fatalf("dev sign-in: status %d, cookie %v", rec.Code, b.cookie)
	}
	if !b.cookie.HttpOnly || !b.cookie.Secure || b.cookie.SameSite != http.SameSiteStrictMode || b.cookie.Path != "/account" {
		t.Errorf("cookie = %+v", b.cookie)
	}
	if body := b.do("GET", "/account").Body.String(); !strings.Contains(body, "This browser") {
		t.Errorf("account page does not list this browser: %s", body)
	}

	if rec := b.do("POST", "/account/signout", "Sec-Fetch-Site", "cross-site"); rec.Code != http.StatusForbidden {
		t.Errorf("cross-site sign-out: status %d, want 403", rec.Code)
	}
	b.do("POST", "/account/signout", "Sec-Fetch-Site", "same-origin")
	if b.cookie != nil {
		t.Error("sign-out kept the cookie")
	}
	if body := b.do("GET", "/account").Body.String(); !strings.Contains(body, "Create a test account") {
		t.Error("still signed in after sign-out")
	}
}

func TestAccountPageSignsOutOtherDevice(t *testing.T) {
	h := testServer(t, Options{DevSignIn: true})
	b := &browser{t: t, h: h}
	b.do("POST", "/account/dev-signin")
	app := devSignIn(t, h) // a different account: its device must not be touched
	if rec := b.do("POST", "/account/devices/"+app.GetDeviceId()+"/signout"); rec.Code != http.StatusSeeOther {
		t.Fatalf("status %d", rec.Code)
	}
	if rec := call(t, h, "GET", "/v1/devices", app.GetAccessToken(), nil); !strings.Contains(rec.Body.String(), app.GetDeviceId()) {
		t.Error("the page signed out another account's device")
	}
}

func TestStylesheetAndSignedOutPage(t *testing.T) {
	h := testServer(t, Options{})
	b := &browser{t: t, h: h}
	if rec := b.do("GET", "/account/style.css"); rec.Code != http.StatusOK || !strings.Contains(rec.Header().Get("Content-Type"), "css") {
		t.Errorf("stylesheet: status %d, type %q", rec.Code, rec.Header().Get("Content-Type"))
	}
	for _, path := range []string{"/account/fonts/ZenMaruGothic-Bold.woff2", "/account/brands/google.svg"} {
		if rec := b.do("GET", path); rec.Code != http.StatusOK {
			t.Errorf("%s: status %d", path, rec.Code)
		}
	}
	if body := b.do("GET", "/account").Body.String(); !strings.Contains(body, "no sign-in methods") {
		t.Errorf("page without sign-in methods: %s", body)
	}
	if rec := b.do("POST", "/account/dev-signin"); rec.Code == http.StatusSeeOther {
		t.Error("dev sign-in works without MEMUKI_DEV_SIGNIN")
	}
}
