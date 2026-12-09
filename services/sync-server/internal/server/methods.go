package server

import (
	"encoding/base64"
	"errors"
	"net/http"
	"net/url"
	"time"

	"github.com/rowan-vr/memuki/services/sync-server/internal/accounts"
)

// Sign-in intents besides signing in.
const (
	intentLink    = "link"    // add a sign-in method to the account
	intentConfirm = "confirm" // prove the signed-in browser is the owner
)

// VerifyAge is how recently a browser must have signed in or confirmed it's
// the owner to change sign-in methods or delete the account.
const VerifyAge = 10 * time.Minute

func recent(session accounts.Session) bool { return time.Since(session.Verified) < VerifyAge }

// notices are the messages the account page shows after an action. Only these
// fixed texts can appear, whatever the URL says.
var notices = map[string]string{
	"linked":             "Sign-in method added.",
	"removed":            "Sign-in method removed.",
	"confirmed":          "Thanks, that's confirmed. You can change your sign-in methods, delete synced collections, or delete your account for the next 10 minutes.",
	"taken":              "That sign-in is already used by another Memuki account, so it can't be added to this one.",
	"not-yours":          "That sign-in isn't one of this account's sign-in methods.",
	"last":               "This is your only sign-in method. Add another one before removing it.",
	"confirm-first":      "Please confirm it's you first.",
	"expired":            "That took too long. Please try again.",
	"collection-deleted": "Collection deleted from the server. It's still on your devices.",
}

func notice(w http.ResponseWriter, r *http.Request, key string) {
	http.Redirect(w, r, "/account?notice="+url.QueryEscape(key), http.StatusSeeOther)
}

type method struct {
	Kind, Name string
	Created    time.Time
	LastUsed   *time.Time
	// Form fields that identify the method for removal.
	Issuer, Subject, PasskeyID string
}

func (s *server) methods(r *http.Request, account string) ([]method, error) {
	identities, passkeys, err := s.accounts.Methods(r.Context(), account)
	if err != nil {
		return nil, err
	}
	var methods []method
	for _, i := range identities {
		name := i.Issuer
		if u, err := url.Parse(i.Issuer); err == nil && u.Host != "" {
			name = u.Host
		}
		for _, p := range s.opts.Providers {
			if p.Issues(i.Issuer) {
				name = p.Name
				break
			}
		}
		methods = append(methods, method{Kind: "identity", Name: name, Created: i.Created, Issuer: i.Issuer, Subject: i.Subject})
	}
	for _, p := range passkeys {
		methods = append(methods, method{Kind: "passkey", Name: "Passkey", Created: p.Created, LastUsed: &p.LastUsed,
			PasskeyID: base64.RawURLEncoding.EncodeToString(p.ID)})
	}
	return methods, nil
}

// changeSession returns the signed-in session if it may change the account;
// otherwise it has already answered the request.
func (s *server) changeSession(w http.ResponseWriter, r *http.Request) (accounts.Session, bool) {
	session, err := s.session(r)
	switch {
	case errors.Is(err, accounts.ErrInvalidToken):
		http.Redirect(w, r, "/account", http.StatusSeeOther)
	case err != nil:
		internalError(w, r, err)
	case !recent(session):
		notice(w, r, "confirm-first")
	default:
		return session, true
	}
	return session, false
}

func (s *server) removeMethod(w http.ResponseWriter, r *http.Request) {
	session, ok := s.changeSession(w, r)
	if !ok {
		return
	}
	var err error
	switch r.PostFormValue("kind") {
	case "identity":
		err = s.accounts.UnlinkIdentity(r.Context(), session.Account, r.PostFormValue("issuer"), r.PostFormValue("subject"))
	case "passkey":
		id, decodeErr := base64.RawURLEncoding.DecodeString(r.PostFormValue("id"))
		err = accounts.ErrNotFound
		if decodeErr == nil {
			err = s.accounts.RemovePasskey(r.Context(), session.Account, id)
		}
	default:
		err = accounts.ErrNotFound
	}
	switch {
	case err == nil:
		notice(w, r, "removed")
	case errors.Is(err, accounts.ErrLastMethod):
		notice(w, r, "last")
	case errors.Is(err, accounts.ErrNotFound):
		http.Redirect(w, r, "/account", http.StatusSeeOther)
	default:
		internalError(w, r, err)
	}
}

func (s *server) deletePage(w http.ResponseWriter, r *http.Request) {
	if _, ok := s.changeSession(w, r); ok {
		render(w, r, "delete.html", page{Title: "Delete account"})
	}
}

func (s *server) deleteAccount(w http.ResponseWriter, r *http.Request) {
	session, ok := s.changeSession(w, r)
	if !ok {
		return
	}
	if err := s.accounts.DeleteAccount(r.Context(), session.Account); err != nil {
		internalError(w, r, err)
		return
	}
	s.sweepMedia(r)
	setSession(w, "", -1)
	p := s.signInPage("")
	p.Notice = "Your Memuki account has been deleted. The data on your devices is still there."
	render(w, r, "signin.html", p)
}
