package server

import (
	"crypto/subtle"
	"encoding/base64"
	"encoding/json"
	"log/slog"
	"net/http"

	"github.com/rowan-vr/memuki/services/sync-server/internal/accounts"
	"github.com/rowan-vr/memuki/services/sync-server/internal/oidc"
)

// startCookie keeps a sign-in's state, nonce, and PKCE verifier until the
// provider sends the browser back. It is SameSite=Lax because that return is a
// cross-site navigation.
const startCookie = "memuki_oidc"

func (s *server) provider(id string) *oidc.Provider {
	for _, p := range s.opts.Providers {
		if p.ID == id {
			return p
		}
	}
	return nil
}

func (s *server) oidcBegin(w http.ResponseWriter, r *http.Request) {
	p := s.provider(r.PathValue("provider"))
	if p == nil {
		http.NotFound(w, r)
		return
	}
	url, start := p.Begin()
	value, _ := json.Marshal(start)
	http.SetCookie(w, &http.Cookie{
		Name: startCookie, Value: base64.RawURLEncoding.EncodeToString(value), Path: "/account/oidc",
		MaxAge: 600, HttpOnly: true, Secure: true, SameSite: http.SameSiteLaxMode,
	})
	http.Redirect(w, r, url, http.StatusSeeOther)
}

func readStart(r *http.Request) (oidc.Start, bool) {
	var start oidc.Start
	c, err := r.Cookie(startCookie)
	if err != nil {
		return start, false
	}
	value, err := base64.RawURLEncoding.DecodeString(c.Value)
	return start, err == nil && json.Unmarshal(value, &start) == nil
}

func (s *server) oidcCallback(w http.ResponseWriter, r *http.Request) {
	start, ok := readStart(r)
	http.SetCookie(w, &http.Cookie{Name: startCookie, Path: "/account/oidc", MaxAge: -1, HttpOnly: true, Secure: true})
	q := r.URL.Query()
	if !ok || subtle.ConstantTimeCompare([]byte(q.Get("state")), []byte(start.State)) != 1 {
		s.signInError(w, r, "This sign-in expired or was started in another browser. Please try again.")
		return
	}
	p := s.provider(start.Provider)
	if p == nil || q.Get("error") != "" {
		s.signInError(w, r, "Sign-in was cancelled.")
		return
	}
	identity, err := p.Finish(r.Context(), q.Get("code"), start)
	if err != nil {
		slog.WarnContext(r.Context(), "OIDC sign-in failed", "provider", p.ID, "err", err)
		s.signInError(w, r, "Signing in with "+p.Name+" didn't work. Please try again.")
		return
	}
	session, _, err := s.accounts.SignIn(r.Context(), identity.Issuer, identity.Subject, accounts.KindWeb, nil)
	if err != nil {
		internalError(w, r, err)
		return
	}
	setSession(w, session.Refresh, int(accounts.WebSessionAge.Seconds()))
	// The session cookie is SameSite=Strict, so it is not sent on a redirect
	// chain that began at the provider. A page of our own moves on to /account
	// as a same-site navigation.
	render(w, r, "continue.html", page{Title: "Signed in"})
}

func (s *server) signInError(w http.ResponseWriter, r *http.Request, message string) {
	w.WriteHeader(http.StatusBadRequest)
	render(w, r, "signin.html", s.signInPage(message))
}

func (s *server) signInPage(message string) page {
	return page{Title: "Sign in", DevSignIn: s.opts.DevSignIn, Passkeys: s.opts.Passkeys != nil, Providers: s.opts.Providers, Error: message}
}
