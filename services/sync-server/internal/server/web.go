package server

import (
	"embed"
	"errors"
	"fmt"
	"html/template"
	"io/fs"
	"net/http"
	"time"

	"github.com/rowan-vr/memuki/services/sync-server/internal/accounts"
	"github.com/rowan-vr/memuki/services/sync-server/internal/batches"
	"github.com/rowan-vr/memuki/services/sync-server/internal/oidc"
)

//go:embed web
var webFiles embed.FS

var pages = template.Must(template.New("").Funcs(template.FuncMap{
	"date": func(t time.Time) string { return t.UTC().Format("2 Jan 2006, 15:04 UTC") },
	"size": size,
}).ParseFS(webFiles, "web/*.html"))

const sessionCookie = "memuki_session"

func (s *server) routeWeb(mux *http.ServeMux) {
	web := http.NewServeMux()
	web.HandleFunc("GET /account", s.accountPage)
	web.HandleFunc("GET /account/style.css", func(w http.ResponseWriter, r *http.Request) {
		http.ServeFileFS(w, r, webFiles, "web/style.css")
	})
	if s.opts.DevSignIn {
		web.HandleFunc("POST /account/dev-signin", s.webDevSignIn)
	}
	static, _ := fs.Sub(webFiles, "web")
	web.Handle("GET /account/fonts/", http.StripPrefix("/account", http.FileServerFS(static)))
	web.Handle("GET /account/brands/", http.StripPrefix("/account", http.FileServerFS(static)))
	web.HandleFunc("GET /account/passkey.js", func(w http.ResponseWriter, r *http.Request) {
		http.ServeFileFS(w, r, webFiles, "web/passkey.js")
	})
	if s.opts.Passkeys != nil {
		web.HandleFunc("POST /account/passkey/register/begin", s.passkeyRegisterBegin)
		web.HandleFunc("POST /account/passkey/register/finish", s.passkeyRegisterFinish)
		web.HandleFunc("POST /account/passkey/login/begin", s.passkeyLoginBegin)
		web.HandleFunc("POST /account/passkey/login/finish", s.passkeyLoginFinish)
		web.HandleFunc("POST /account/passkey/add/begin", s.passkeyAddBegin)
		web.HandleFunc("POST /account/passkey/add/finish", s.passkeyAddFinish)
		web.HandleFunc("POST /account/passkey/confirm/begin", s.passkeyConfirmBegin)
		web.HandleFunc("POST /account/passkey/confirm/finish", s.passkeyConfirmFinish)
	}
	web.HandleFunc("GET /account/oidc/{provider}", s.oidcBegin)
	web.HandleFunc("GET "+oidc.CallbackPath, s.oidcCallback)
	web.HandleFunc("GET /account/oidc/finish", s.oidcFinish)
	web.HandleFunc("POST /account/methods/remove", s.removeMethod)
	web.HandleFunc("GET /account/delete", s.deletePage)
	web.HandleFunc("POST /account/delete", s.deleteAccount)
	web.HandleFunc("POST /account/collections/{id}/delete", s.webDeleteCollection)
	web.HandleFunc("POST /account/signout", s.webSignOut)
	web.HandleFunc("POST /account/devices/{id}/signout", s.webSignOutDevice)
	// Form posts must come from the page itself (Sec-Fetch-Site / Origin).
	mux.Handle("/account", webHeaders(http.NewCrossOriginProtection().Handler(web)))
	mux.Handle("/account/", webHeaders(http.NewCrossOriginProtection().Handler(web)))
}

func webHeaders(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		h := w.Header()
		h.Set("Content-Security-Policy", "default-src 'none'; script-src 'self'; connect-src 'self'; style-src 'self'; font-src 'self'; img-src 'self'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'")
		h.Set("X-Content-Type-Options", "nosniff")
		h.Set("Referrer-Policy", "no-referrer")
		h.Set("Cache-Control", "no-store")
		next.ServeHTTP(w, r)
	})
}

// session returns the browser's signed-in session, if any.
func (s *server) session(r *http.Request) (accounts.Session, error) {
	c, err := r.Cookie(sessionCookie)
	if err != nil {
		return accounts.Session{}, accounts.ErrInvalidToken
	}
	return s.accounts.WebSession(r.Context(), c.Value)
}

// setSession sets the session cookie; maxAge < 0 deletes it.
func setSession(w http.ResponseWriter, token string, maxAge int) {
	http.SetCookie(w, &http.Cookie{
		Name: sessionCookie, Value: token, Path: "/account",
		MaxAge: maxAge, HttpOnly: true, Secure: true, SameSite: http.SameSiteStrictMode,
	})
}

type page struct {
	Title       string
	DevSignIn   bool
	Passkeys    bool
	Providers   []*oidc.Provider
	Error       string
	Notice      string
	Next        string // where continue.html goes
	Devices     []webDevice
	Methods     []method
	Recent      bool // may change sign-in methods and delete the account
	Account     string
	Usage       int64
	Quota       int64 // 0 for no limit
	Collections []batches.Collection
}

// size formats a byte count with binary units, as "1.5 MB".
func size(n int64) string {
	if n < 1024 {
		return fmt.Sprintf("%d bytes", n)
	}
	v, unit := float64(n)/1024, 0
	for ; v >= 1024 && unit < 3; unit++ {
		v /= 1024
	}
	return fmt.Sprintf("%.1f %s", v, []string{"KB", "MB", "GB", "TB"}[unit])
}

type webDevice struct {
	accounts.Device
	Current bool
}

func render(w http.ResponseWriter, r *http.Request, name string, p page) {
	w.Header().Set("Content-Type", "text/html; charset=utf-8")
	if err := pages.ExecuteTemplate(w, name, p); err != nil {
		internalError(w, r, err)
	}
}

func (s *server) accountPage(w http.ResponseWriter, r *http.Request) {
	session, err := s.session(r)
	if errors.Is(err, accounts.ErrInvalidToken) {
		render(w, r, "signin.html", s.signInPage(""))
		return
	}
	if err != nil {
		internalError(w, r, err)
		return
	}
	devices, err := s.accounts.Devices(r.Context(), session.Account)
	if err != nil {
		internalError(w, r, err)
		return
	}
	methods, err := s.methods(r, session.Account)
	if err != nil {
		internalError(w, r, err)
		return
	}
	usage, quota, err := s.batches.Usage(r.Context(), session.Account)
	if err != nil {
		internalError(w, r, err)
		return
	}
	collections, err := s.batches.Collections(r.Context(), session.Account, session.Device)
	if err != nil {
		internalError(w, r, err)
		return
	}
	p := page{Account: session.Account, Usage: usage, Quota: quota, Collections: collections, Title: "Account", Passkeys: s.opts.Passkeys != nil, Providers: s.opts.Providers,
		Notice: notices[r.URL.Query().Get("notice")], Methods: methods, Recent: recent(session)}
	for _, d := range devices {
		p.Devices = append(p.Devices, webDevice{Device: d, Current: d.ID == session.Device})
	}
	render(w, r, "account.html", p)
}

func (s *server) webDevSignIn(w http.ResponseWriter, r *http.Request) {
	session, err := s.accounts.CreateAccount(r.Context(), accounts.KindWeb, nil)
	if err != nil {
		internalError(w, r, err)
		return
	}
	setSession(w, session.Refresh, int(accounts.WebSessionAge.Seconds()))
	http.Redirect(w, r, "/account", http.StatusSeeOther)
}

func (s *server) webSignOut(w http.ResponseWriter, r *http.Request) {
	if session, err := s.session(r); err == nil {
		if _, err := s.accounts.SignOut(r.Context(), session.Account, session.Device); err != nil {
			internalError(w, r, err)
			return
		}
	}
	setSession(w, "", -1)
	http.Redirect(w, r, "/account", http.StatusSeeOther)
}

func (s *server) webSignOutDevice(w http.ResponseWriter, r *http.Request) {
	session, err := s.session(r)
	if err == nil {
		_, err = s.accounts.SignOut(r.Context(), session.Account, r.PathValue("id"))
	}
	if err != nil && !errors.Is(err, accounts.ErrInvalidToken) {
		internalError(w, r, err)
		return
	}
	http.Redirect(w, r, "/account", http.StatusSeeOther)
}
