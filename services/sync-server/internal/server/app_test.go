package server

import (
	"context"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/descope/virtualwebauthn"
	"github.com/golang-jwt/jwt/v5"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/rowan-vr/memuki/services/sync-server/internal/auth"
	"github.com/rowan-vr/memuki/services/sync-server/internal/oidc"
	"github.com/rowan-vr/memuki/services/sync-server/internal/oidc/oidctest"
	"github.com/rowan-vr/memuki/services/sync-server/internal/syncpb"
)

const appRedirect = "http://127.0.0.1:4321/callback"

// pkce is a verifier and its S256 challenge, as the app makes them.
func pkce() (verifier, challenge string) {
	verifier = rand.Text() + rand.Text()
	sum := sha256.Sum256([]byte(verifier))
	return verifier, base64.RawURLEncoding.EncodeToString(sum[:])
}

// appProvider is a provider whose desktop app client is "desktop".
func appProvider(t *testing.T) (*oidctest.Provider, *oidc.Provider) {
	t.Helper()
	fake := oidctest.New(t, "client", "user-1")
	path := filepath.Join(t.TempDir(), "providers.json")
	json := `{"oidc": [{"name": "Test", "issuer": "` + fake.URL + `", "client_id": "client", "desktop_client_id": "desktop"}]}`
	if err := os.WriteFile(path, []byte(json), 0o600); err != nil {
		t.Fatal(err)
	}
	providers, err := oidc.Load(context.Background(), path, "https://sync.example.org")
	if err != nil {
		t.Fatal(err)
	}
	return fake, providers[0]
}

// nativeProof is what the app sends after signing in as subject with the
// provider itself: an ID token for its desktop client with a nonce from this
// server.
func nativeProof(t *testing.T, h http.Handler, fake *oidctest.Provider, subject string) *syncpb.ProviderProof {
	t.Helper()
	nonce := decode(t, call(t, h, "POST", "/v1/auth/oidc/nonce", "", nil), &syncpb.OidcNonce{}).GetNonce()
	return &syncpb.ProviderProof{Provider: "test", IdToken: fake.IDToken(jwt.MapClaims{"aud": "desktop", "nonce": nonce, "sub": subject})}
}

func nativeSignIn(t *testing.T, h http.Handler, proof *syncpb.ProviderProof) *httptest.ResponseRecorder {
	t.Helper()
	return call(t, h, "POST", "/v1/auth/oidc", "", &syncpb.OidcSignInRequest{Provider: proof.GetProvider(), IdToken: proof.GetIdToken()})
}

func codeSignIn(t *testing.T, h http.Handler, code, verifier string) *httptest.ResponseRecorder {
	t.Helper()
	return call(t, h, "POST", "/v1/auth/code", "", &syncpb.CodeSignInRequest{Code: code, CodeVerifier: verifier})
}

// ageDevice makes the session's confirmation too old to change the account.
func ageDevice(t *testing.T, pool *pgxpool.Pool, session *syncpb.Session) {
	t.Helper()
	if _, err := pool.Exec(context.Background(), `UPDATE devices SET verified_at = now() - interval '11 minutes'
		WHERE id = (SELECT device_id FROM refresh_tokens WHERE hash = $1)`, auth.HashToken(session.GetRefreshToken())); err != nil {
		t.Fatal(err)
	}
}

func TestAuthMethods(t *testing.T) {
	_, p := appProvider(t)
	p.IOSClientID, p.AndroidClientID, p.IOSNative = "ios", "web", true
	h := New(unreachable(t), nil, Options{Providers: []*oidc.Provider{p}, Passkeys: relyingParty(t)})
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, newRequest("GET", "/v1/auth/methods", nil))
	methods := decode(t, rec, &syncpb.AuthMethods{})
	got := methods.GetProviders()
	if len(got) != 1 || got[0].GetId() != "test" || got[0].GetClientId() != "desktop" || !got[0].GetNative() ||
		got[0].GetIssuer() != p.Issuer() || !methods.GetPasskeys() ||
		got[0].GetIosClientId() != "ios" || got[0].GetAndroidClientId() != "web" || !got[0].GetIosNative() {
		t.Errorf("methods = %v", methods)
	}
}

func TestAppNativeSignIn(t *testing.T) {
	fake, p := appProvider(t)
	h := testServer(t, Options{Providers: []*oidc.Provider{p}})

	proof := nativeProof(t, h, fake, rand.Text())
	if session := decode(t, nativeSignIn(t, h, proof), &syncpb.Session{}); session.GetRefreshToken() == "" {
		t.Fatal("no session")
	}
	if code := nativeSignIn(t, h, proof).Code; code != http.StatusUnauthorized {
		t.Errorf("replayed token: status %d", code)
	}
	nonce := decode(t, call(t, h, "POST", "/v1/auth/oidc/nonce", "", nil), &syncpb.OidcNonce{}).GetNonce()
	for name, token := range map[string]string{
		"nonce not from this server": fake.IDToken(jwt.MapClaims{"aud": "desktop", "nonce": rand.Text()}),
		"web client token":           fake.IDToken(jwt.MapClaims{"nonce": nonce}),
	} {
		if code := nativeSignIn(t, h, &syncpb.ProviderProof{Provider: "test", IdToken: token}).Code; code != http.StatusUnauthorized {
			t.Errorf("%s: status %d", name, code)
		}
	}
	if code := nativeSignIn(t, h, &syncpb.ProviderProof{Provider: "nope", IdToken: "x"}).Code; code != http.StatusNotFound {
		t.Errorf("unknown provider: status %d", code)
	}
}

// appBrowserCode runs a browser sign-in for the app and returns the code
// the server sends to its loopback address.
func appBrowserCode(t *testing.T, b *browser, fake *oidctest.Provider, challenge string) string {
	t.Helper()
	rec := b.do("GET", "/account/app/test?"+url.Values{"redirect_uri": {appRedirect}, "state": {"s"}, "code_challenge": {challenge}}.Encode())
	loc, _ := url.Parse(rec.Header().Get("Location"))
	if rec.Code != http.StatusSeeOther || !strings.HasPrefix(loc.String(), fake.URL) {
		t.Fatalf("begin: status %d, location %s", rec.Code, loc)
	}
	var start *http.Cookie
	for _, c := range rec.Result().Cookies() {
		if c.Name == startCookie {
			start = c
		}
	}
	fake.SetClaim("nonce", loc.Query().Get("nonce"))
	rec = b.do("GET", oidc.CallbackPath+"?code=c&state="+loc.Query().Get("state"), "Cookie", start.Name+"="+start.Value)
	back, _ := url.Parse(rec.Header().Get("Location"))
	if rec.Code != http.StatusSeeOther || !strings.HasPrefix(back.String(), appRedirect+"?") || back.Query().Get("state") != "s" {
		t.Fatalf("callback: status %d, location %s", rec.Code, back)
	}
	return back.Query().Get("code")
}

func TestAppBrowserSignIn(t *testing.T) {
	fake, p := appProvider(t)
	h := testServer(t, Options{Providers: []*oidc.Provider{p}})
	b := &browser{t: t, h: h}
	fake.SetClaim("sub", rand.Text())

	verifier, challenge := pkce()
	code := appBrowserCode(t, b, fake, challenge)
	if b.cookie != nil {
		t.Error("the browser was signed in too")
	}
	decode(t, codeSignIn(t, h, code, verifier), &syncpb.Session{})
	if status := codeSignIn(t, h, code, verifier).Code; status != http.StatusUnauthorized {
		t.Errorf("code used twice: status %d", status)
	}

	// A wrong verifier uses the code up.
	code = appBrowserCode(t, b, fake, challenge)
	if status := codeSignIn(t, h, code, "wrong").Code; status != http.StatusUnauthorized {
		t.Errorf("wrong verifier: status %d", status)
	}
	if status := codeSignIn(t, h, code, verifier).Code; status != http.StatusUnauthorized {
		t.Errorf("after a wrong verifier: status %d", status)
	}

	for name, q := range map[string]url.Values{
		"not loopback":     {"redirect_uri": {"https://evil.example/cb"}, "state": {"s"}, "code_challenge": {challenge}},
		"no port":          {"redirect_uri": {"http://127.0.0.1/cb"}, "state": {"s"}, "code_challenge": {challenge}},
		"https":            {"redirect_uri": {"https://127.0.0.1:1/cb"}, "state": {"s"}, "code_challenge": {challenge}},
		"user info":        {"redirect_uri": {"http://u@localhost:1/cb"}, "state": {"s"}, "code_challenge": {challenge}},
		"fragment":         {"redirect_uri": {"http://[::1]:1/cb#x"}, "state": {"s"}, "code_challenge": {challenge}},
		"no state":         {"redirect_uri": {appRedirect}, "code_challenge": {challenge}},
		"no challenge":     {"redirect_uri": {appRedirect}, "state": {"s"}},
		"unknown provider": nil,
	} {
		path := "/account/app/test?" + q.Encode()
		if q == nil {
			path = "/account/app/nope"
		}
		if code := b.do("GET", path).Code; code != http.StatusNotFound {
			t.Errorf("%s: status %d", name, code)
		}
	}
}

func TestAppRedirectOK(t *testing.T) {
	for raw, want := range map[string]bool{
		appRedirect:                      true,
		mobileRedirect:                   true,
		"net.memuki.memuki://callback#x": false,
		"net.memuki.memuki://other":      false,
		"net.memuki.memuki:/callback":    false,
		"other.app:/callback":            false,
	} {
		u, _ := url.Parse(raw)
		if got := appRedirectOK(u); got != want {
			t.Errorf("%s: %v, want %v", raw, got, want)
		}
	}
}

func methodCount(t *testing.T, h http.Handler, token string) int {
	t.Helper()
	return len(decode(t, call(t, h, "GET", "/v1/account", token, nil), &syncpb.AccountInfo{}).GetMethods())
}

func TestAppAccount(t *testing.T) {
	fake, p := appProvider(t)
	media := t.TempDir()
	h, pool := testServerPool(t, Options{Providers: []*oidc.Provider{p}, MediaDir: media})
	first, second := rand.Text(), rand.Text()
	session := decode(t, nativeSignIn(t, h, nativeProof(t, h, fake, first)), &syncpb.Session{})
	token := session.GetAccessToken()

	info := decode(t, call(t, h, "GET", "/v1/account", token, nil), &syncpb.AccountInfo{})
	if len(info.GetMethods()) != 1 || info.GetMethods()[0].GetPasskey() || info.GetVerifiedUntil() == nil {
		t.Fatalf("account = %v", info)
	}

	// Linking and removing need a recent confirmation.
	ageDevice(t, pool, session)
	if code := call(t, h, "POST", "/v1/account/methods", token, nativeProof(t, h, fake, second)).Code; code != http.StatusForbidden {
		t.Errorf("link without a recent confirmation: status %d", code)
	}
	if code := call(t, h, "DELETE", "/v1/account", token, nil).Code; code != http.StatusForbidden {
		t.Errorf("delete without a recent confirmation: status %d", code)
	}
	if code := call(t, h, "POST", "/v1/account/confirm", token, nativeProof(t, h, fake, rand.Text())).Code; code != http.StatusForbidden {
		t.Errorf("confirm as someone else: status %d", code)
	}
	if code := call(t, h, "POST", "/v1/account/confirm", token, &syncpb.ProviderProof{Code: "nope", CodeVerifier: "v"}).Code; code != http.StatusUnauthorized {
		t.Errorf("confirm with a bad code: status %d", code)
	}
	decode(t, call(t, h, "POST", "/v1/account/confirm", token, nativeProof(t, h, fake, first)), &syncpb.AccountInfo{})

	if n := len(decode(t, call(t, h, "POST", "/v1/account/methods", token, nativeProof(t, h, fake, second)), &syncpb.AccountInfo{}).GetMethods()); n != 2 {
		t.Errorf("after linking: %d methods", n)
	}
	other := decode(t, nativeSignIn(t, h, nativeProof(t, h, fake, rand.Text())), &syncpb.Session{}).GetAccessToken()
	if code := call(t, h, "POST", "/v1/account/methods", other, nativeProof(t, h, fake, second)).Code; code != http.StatusConflict {
		t.Errorf("linking another account's sign-in: status %d", code)
	}

	id := func(subject string) string {
		return "identity:" + base64.RawURLEncoding.EncodeToString([]byte(fake.URL+"\n"+subject))
	}
	for name, method := range map[string]string{"unknown kind": "nope:x", "bad base64": "passkey:!", "no subject": "identity:eA", "someone else's": id(rand.Text())} {
		if code := call(t, h, "DELETE", "/v1/account/methods/"+url.PathEscape(method), token, nil).Code; code != http.StatusNotFound {
			t.Errorf("remove %s: status %d", name, code)
		}
	}
	if n := len(decode(t, call(t, h, "DELETE", "/v1/account/methods/"+url.PathEscape(id(second)), token, nil), &syncpb.AccountInfo{}).GetMethods()); n != 1 {
		t.Errorf("after removing: %d methods", n)
	}
	if code := call(t, h, "DELETE", "/v1/account/methods/"+url.PathEscape(id(first)), token, nil).Code; code != http.StatusConflict {
		t.Errorf("remove the only method: status %d", code)
	}

	// Deleting the account removes its media files too.
	col := uuid.NewString()
	decode(t, pushBatch(t, h, token, col, []byte("x")), &syncpb.PushResponse{})
	if code := rawCall(h, "PUT", "/v1/collections/"+col+"/media/"+strings.Repeat("a", 64)+"/0", token, []byte("m")).Code; code != http.StatusNoContent {
		t.Fatalf("media chunk: status %d", code)
	}
	if code := call(t, h, "DELETE", "/v1/account", token, nil).Code; code != http.StatusNoContent {
		t.Fatalf("delete: status %d", code)
	}
	if _, err := os.Stat(filepath.Join(media, col)); !os.IsNotExist(err) {
		t.Errorf("media left after deleting the account: %v", err)
	}
	if code := call(t, h, "GET", "/v1/account", token, nil).Code; code != http.StatusUnauthorized {
		t.Errorf("account after deleting: status %d", code)
	}
	if code := call(t, h, "POST", "/v1/account/methods/x", token, nil).Code; code != http.StatusMethodNotAllowed {
		t.Errorf("POST a method: status %d", code)
	}
}

// appPasskeyPage opens the app's passkey page and returns its handoff cookie
// (nil when the page refused, with the status).
func appPasskeyPage(t *testing.T, h http.Handler, mode, ticket, challenge string) (*http.Cookie, int) {
	t.Helper()
	q := url.Values{"mode": {mode}, "redirect_uri": {appRedirect}, "state": {"s"}, "code_challenge": {challenge}}
	if ticket != "" {
		q.Set("ticket", ticket)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, newRequest("GET", "/account/app/passkey?"+q.Encode(), nil))
	return handoffCookie(rec), rec.Code
}

func handoffCookie(rec *httptest.ResponseRecorder) *http.Cookie {
	for _, c := range rec.Result().Cookies() {
		if c.Name == appPasskeyCookie && c.MaxAge > 0 {
			return c
		}
	}
	return nil
}

func appPasskeyPost(h http.Handler, path, body string, c *http.Cookie) *httptest.ResponseRecorder {
	req := newRequest("POST", "/account/app/passkey/"+path, strings.NewReader(body))
	if c != nil {
		req.AddCookie(c)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

// appPasskey runs the app's passkey page in mode and returns the code sent to
// the app (empty when it failed, with the finish response).
func appPasskey(t *testing.T, h http.Handler, mode, ticket, challenge string, a *virtualwebauthn.Authenticator, cred virtualwebauthn.Credential) (string, *httptest.ResponseRecorder) {
	t.Helper()
	c, status := appPasskeyPage(t, h, mode, ticket, challenge)
	if c == nil || c.SameSite != http.SameSiteStrictMode || c.Path != "/account/app/passkey" {
		t.Fatalf("%s page: status %d, cookie %+v", mode, status, c)
	}
	begin := "begin"
	if mode == modeCreate {
		begin = "new/begin"
	}
	rec := appPasskeyPost(h, begin, "", c)
	if rec.Code != http.StatusOK {
		t.Fatalf("%s begin: status %d: %s", mode, rec.Code, rec.Body)
	}
	c = handoffCookie(rec)
	var response string
	if mode == modeCreate || mode == modeAdd {
		parsed, err := virtualwebauthn.ParseAttestationOptions(rec.Body.String())
		if err != nil {
			t.Fatal(err)
		}
		a.Options.UserHandle = []byte(parsed.UserID)
		response = virtualwebauthn.CreateAttestationResponse(rp, *a, cred, *parsed)
	} else {
		parsed, err := virtualwebauthn.ParseAssertionOptions(rec.Body.String())
		if err != nil {
			t.Fatal(err)
		}
		response = virtualwebauthn.CreateAssertionResponse(rp, *a, cred, *parsed)
	}
	rec = appPasskeyPost(h, strings.Replace(begin, "begin", "finish", 1), response, c)
	var result struct{ Next string }
	if rec.Code != http.StatusOK || json.Unmarshal(rec.Body.Bytes(), &result) != nil {
		return "", rec
	}
	next, _ := url.Parse(result.Next)
	if !strings.HasPrefix(result.Next, appRedirect+"?") || next.Query().Get("state") != "s" {
		t.Fatalf("%s: next = %s", mode, result.Next)
	}
	return next.Query().Get("code"), rec
}

func ticket(t *testing.T, h http.Handler, token, mode string) *httptest.ResponseRecorder {
	t.Helper()
	return call(t, h, "POST", "/v1/account/passkey-ticket", token, &syncpb.PasskeyTicketRequest{Mode: mode})
}

func TestAppPasskey(t *testing.T) {
	fake, p := appProvider(t)
	h, pool := testServerPool(t, Options{Providers: []*oidc.Provider{p}, Passkeys: relyingParty(t)})
	a := virtualwebauthn.NewAuthenticator()
	cred := virtualwebauthn.NewCredential(virtualwebauthn.KeyTypeEC2)
	verifier, challenge := pkce()

	code, rec := appPasskey(t, h, modeCreate, "", challenge, &a, cred)
	if code == "" {
		t.Fatalf("create: status %d: %s", rec.Code, rec.Body)
	}
	created := decode(t, codeSignIn(t, h, code, verifier), &syncpb.Session{})
	if n := len(decode(t, call(t, h, "GET", "/v1/devices", created.GetAccessToken(), nil), &syncpb.DeviceList{}).GetDevices()); n != 1 {
		t.Errorf("new account has %d devices, want only the app", n)
	}

	cred.Counter = 1
	if code, rec = appPasskey(t, h, modeSignIn, "", challenge, &a, cred); code == "" {
		t.Fatalf("sign in: status %d: %s", rec.Code, rec.Body)
	}
	session := decode(t, codeSignIn(t, h, code, verifier), &syncpb.Session{})
	token := session.GetAccessToken()
	if n := len(decode(t, call(t, h, "GET", "/v1/devices", token, nil), &syncpb.DeviceList{}).GetDevices()); n != 2 {
		t.Errorf("signed in to an account with %d devices, want the created one (2)", n)
	}

	// Someone without a passkey creates one from the sign-in page.
	c, _ := appPasskeyPage(t, h, modeSignIn, "", challenge)
	if rec := appPasskeyPost(h, "new/begin", "", c); rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), `"user"`) {
		t.Errorf("create from the sign-in page: status %d: %s", rec.Code, rec.Body)
	}

	// Confirming: the ticket names the account; the code goes to confirm.
	ageDevice(t, pool, session)
	if code := ticket(t, h, token, modeAdd).Code; code != http.StatusForbidden {
		t.Errorf("add ticket without a recent confirmation: status %d", code)
	}
	confirm := decode(t, ticket(t, h, token, modeConfirm), &syncpb.PasskeyTicket{}).GetTicket()
	cred.Counter = 2
	if code, rec = appPasskey(t, h, modeConfirm, confirm, challenge, &a, cred); code == "" {
		t.Fatalf("confirm: status %d: %s", rec.Code, rec.Body)
	}
	decode(t, call(t, h, "POST", "/v1/account/confirm", token, &syncpb.ProviderProof{Code: code, CodeVerifier: verifier}), &syncpb.AccountInfo{})
	cred.Counter = 3
	if code, _ = appPasskey(t, h, modeConfirm, decode(t, ticket(t, h, token, modeConfirm), &syncpb.PasskeyTicket{}).GetTicket(), challenge, &a, cred); code == "" {
		t.Fatal("second confirm failed")
	}
	if code := call(t, h, "POST", "/v1/account/methods", token, &syncpb.ProviderProof{Code: code, CodeVerifier: verifier}).Code; code != http.StatusBadRequest {
		t.Errorf("linking a passkey code: status %d", code)
	}

	add := decode(t, ticket(t, h, token, modeAdd), &syncpb.PasskeyTicket{}).GetTicket()
	if _, status := appPasskeyPage(t, h, modeConfirm, add, challenge); status != http.StatusBadRequest {
		t.Errorf("add ticket used to confirm: status %d", status)
	}
	add = decode(t, ticket(t, h, token, modeAdd), &syncpb.PasskeyTicket{}).GetTicket()
	a2 := virtualwebauthn.NewAuthenticator()
	if code, rec = appPasskey(t, h, modeAdd, add, challenge, &a2, virtualwebauthn.NewCredential(virtualwebauthn.KeyTypeEC2)); code == "" {
		t.Fatalf("add: status %d: %s", rec.Code, rec.Body)
	}
	if n := methodCount(t, h, token); n != 2 {
		t.Errorf("after adding: %d methods", n)
	}

	// An account without passkeys can't confirm with one.
	other := decode(t, nativeSignIn(t, h, nativeProof(t, h, fake, rand.Text())), &syncpb.Session{}).GetAccessToken()
	c, _ = appPasskeyPage(t, h, modeConfirm, decode(t, ticket(t, h, other, modeConfirm), &syncpb.PasskeyTicket{}).GetTicket(), challenge)
	if rec := appPasskeyPost(h, "begin", "", c); rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), "no passkeys") {
		t.Errorf("confirm without passkeys: status %d: %s", rec.Code, rec.Body)
	}
}

func TestAppPasskeyRejects(t *testing.T) {
	h := testServer(t, Options{Passkeys: relyingParty(t), DevSignIn: true})
	_, challenge := pkce()
	token := devSignIn(t, h).GetAccessToken()

	for name, tc := range map[string]struct{ mode, ticket string }{
		"unknown mode":       {"nope", ""},
		"confirm, no ticket": {modeConfirm, ""},
		"unknown ticket":     {modeAdd, "nope"},
	} {
		if c, status := appPasskeyPage(t, h, tc.mode, tc.ticket, challenge); c != nil || status == http.StatusOK {
			t.Errorf("%s: status %d", name, status)
		}
	}
	if code := ticket(t, h, token, modeSignIn).Code; code != http.StatusBadRequest {
		t.Errorf("sign-in ticket: status %d", code)
	}
	if c, status := appPasskeyPage(t, h, modeSignIn, "", "short"); c != nil || status != http.StatusNotFound {
		t.Errorf("short challenge: status %d", status)
	}

	if rec := appPasskeyPost(h, "begin", "", nil); rec.Code != http.StatusBadRequest {
		t.Errorf("begin without the page: status %d", rec.Code)
	}
	c, _ := appPasskeyPage(t, h, modeSignIn, "", challenge)
	if rec := appPasskeyPost(h, "finish", "{}", c); rec.Code != http.StatusBadRequest {
		t.Errorf("finish before begin: status %d", rec.Code)
	}

	// A failed passkey can be tried again on the same page.
	c, _ = appPasskeyPage(t, h, modeCreate, "", challenge)
	rec := appPasskeyPost(h, "begin", "", c)
	c = handoffCookie(rec)
	rec = appPasskeyPost(h, "finish", "{}", c)
	if rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), "didn't work") {
		t.Fatalf("bad registration: status %d: %s", rec.Code, rec.Body)
	}
	if rec = appPasskeyPost(h, "begin", "", handoffCookie(rec)); rec.Code != http.StatusOK {
		t.Errorf("retry: status %d: %s", rec.Code, rec.Body)
	}
	rec = appPasskeyPost(h, "finish", "{}", handoffCookie(appPasskeyPost(h, "begin", "", mustPage(t, h, modeSignIn, challenge))))
	if rec.Code != http.StatusBadRequest || !strings.Contains(rec.Body.String(), "isn't registered") {
		t.Errorf("bad sign-in: status %d: %s", rec.Code, rec.Body)
	}

	off := testServer(t, Options{})
	if _, status := appPasskeyPage(t, off, modeSignIn, "", challenge); status != http.StatusNotFound {
		t.Errorf("passkeys off: status %d", status)
	}
}

func mustPage(t *testing.T, h http.Handler, mode, challenge string) *http.Cookie {
	t.Helper()
	c, status := appPasskeyPage(t, h, mode, "", challenge)
	if c == nil {
		t.Fatalf("%s page: status %d", mode, status)
	}
	return c
}
