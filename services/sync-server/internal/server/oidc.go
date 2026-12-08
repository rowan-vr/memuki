package server

import (
	"crypto/subtle"
	"encoding/base64"
	"encoding/json"
	"errors"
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
	intent := r.URL.Query().Get("intent")
	if p == nil || (intent != "" && intent != intentLink && intent != intentConfirm) {
		http.NotFound(w, r)
		return
	}
	if intent != "" {
		// Linking and confirming are for the signed-in browser.
		session, err := s.session(r)
		if err != nil || (intent == intentLink && !recent(session)) {
			http.Redirect(w, r, "/account", http.StatusSeeOther)
			return
		}
	}
	url, start := p.Begin(intent)
	setStart(w, start)
	http.Redirect(w, r, url, http.StatusSeeOther)
}

func setStart(w http.ResponseWriter, start oidc.Start) {
	value, _ := json.Marshal(start)
	http.SetCookie(w, &http.Cookie{
		Name: startCookie, Value: base64.RawURLEncoding.EncodeToString(value), Path: "/account/oidc",
		MaxAge: 600, HttpOnly: true, Secure: true, SameSite: http.SameSiteLaxMode,
	})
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
	if start.App != nil {
		s.appCallback(w, r, p, identity, start)
		return
	}
	// The session cookie is SameSite=Strict, so it is not sent on a redirect
	// chain that began at the provider. A page of our own moves on as a
	// same-site navigation.
	if start.Intent == "" {
		session, _, err := s.accounts.SignIn(r.Context(), identity.Issuer, identity.Subject, accounts.KindWeb, nil)
		if err != nil {
			internalError(w, r, err)
			return
		}
		setSession(w, session.Refresh, int(accounts.WebSessionAge.Seconds()))
		render(w, r, "continue.html", page{Title: "Signed in", Next: "/account"})
		return
	}
	// Linking and confirming need the session, so the identity waits for that
	// next request, under a cookie only this browser has.
	data, _ := json.Marshal(pendingIdentity{Identity: identity, Intent: start.Intent, Provider: p.ID})
	id, err := s.accounts.SaveChallenge(r.Context(), data)
	if err != nil {
		internalError(w, r, err)
		return
	}
	http.SetCookie(w, &http.Cookie{
		Name: pendingCookie, Value: id, Path: "/account/oidc",
		MaxAge: int(accounts.ChallengeAge.Seconds()), HttpOnly: true, Secure: true, SameSite: http.SameSiteStrictMode,
	})
	render(w, r, "continue.html", page{Title: "Continue", Next: "/account/oidc/finish"})
}

// pendingCookie names a verified provider identity waiting to be linked or to
// confirm the signed-in browser.
const pendingCookie = "memuki_oidc_pending"

type pendingIdentity struct {
	oidc.Identity
	Intent, Provider string
}

func (s *server) oidcFinish(w http.ResponseWriter, r *http.Request) {
	http.SetCookie(w, &http.Cookie{Name: pendingCookie, Path: "/account/oidc", MaxAge: -1, HttpOnly: true, Secure: true})
	session, err := s.session(r)
	c, cookieErr := r.Cookie(pendingCookie)
	if err != nil || cookieErr != nil {
		http.Redirect(w, r, "/account", http.StatusSeeOther)
		return
	}
	data, err := s.accounts.TakeChallenge(r.Context(), c.Value)
	var pending pendingIdentity
	if err == nil {
		err = json.Unmarshal(data, &pending)
	}
	if errors.Is(err, accounts.ErrNotFound) {
		notice(w, r, "expired")
		return
	}
	if err != nil {
		internalError(w, r, err)
		return
	}
	switch pending.Intent {
	case intentLink:
		if !recent(session) {
			notice(w, r, "confirm-first")
			return
		}
		err = s.accounts.LinkIdentity(r.Context(), session.Account, pending.Issuer, pending.Subject)
		if errors.Is(err, accounts.ErrTaken) {
			notice(w, r, "taken")
			return
		}
		if err == nil {
			notice(w, r, "linked")
			return
		}
	case intentConfirm:
		var owner string
		owner, err = s.accounts.IdentityAccount(r.Context(), pending.Issuer, pending.Subject)
		if errors.Is(err, accounts.ErrNotFound) || (err == nil && owner != session.Account) {
			notice(w, r, "not-yours")
			return
		}
		if err == nil {
			if err = s.accounts.Verify(r.Context(), session.Device); err == nil {
				notice(w, r, "confirmed")
				return
			}
		}
	}
	internalError(w, r, err)
}

func (s *server) signInError(w http.ResponseWriter, r *http.Request, message string) {
	w.WriteHeader(http.StatusBadRequest)
	render(w, r, "signin.html", s.signInPage(message))
}

func (s *server) signInPage(message string) page {
	return page{Title: "Sign in", DevSignIn: s.opts.DevSignIn, Passkeys: s.opts.Passkeys != nil, Providers: s.opts.Providers, Error: message}
}
