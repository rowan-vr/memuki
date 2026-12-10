package server

import (
	"crypto/rand"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"net/url"

	"github.com/go-webauthn/webauthn/protocol"
	"github.com/go-webauthn/webauthn/webauthn"

	"github.com/rowan-vr/memuki/services/sync-server/internal/accounts"
	"github.com/rowan-vr/memuki/services/sync-server/internal/auth"
	"github.com/rowan-vr/memuki/services/sync-server/internal/oidc"
	"github.com/rowan-vr/memuki/services/sync-server/internal/syncpb"
)

// Passkeys for apps without a system passkey API (Linux): the app opens
// /account/app/passkey in the browser, which runs the ceremony and sends a
// code to the app's loopback address, as for a provider sign-in.
//
// Modes: signin and create need nothing more; confirm and add act on the
// app's account, named by a single-use ticket the app gets over its API.
const (
	modeSignIn  = "signin"
	modeCreate  = "create"
	modeConfirm = "confirm"
	modeAdd     = "add"
)

// appPasskeyCookie names the handoff in progress for the page's requests.
const appPasskeyCookie = "memuki_app_passkey"

// passkeyHandoff is what the page's requests need: the mode, the account for
// confirm and add, where the app waits, and the ceremony once begun.
type passkeyHandoff struct {
	Mode, Account, Ticket string
	App                   oidc.AppStart
	Session               *webauthn.SessionData `json:",omitempty"`
}

func (s *server) routeAppPasskey(mux *http.ServeMux) {
	mux.HandleFunc("POST /v1/account/passkey-ticket", s.authed(s.passkeyTicket))
	if s.opts.Passkeys == nil {
		return
	}
	protect := func(h http.HandlerFunc) http.Handler {
		return webHeaders(http.NewCrossOriginProtection().Handler(h))
	}
	// Sign-in and create share a handoff: the page posts under /new to create,
	// as when someone without a passkey asks for one.
	mux.Handle("POST /account/app/passkey/begin", protect(s.appPasskeyBegin(false)))
	mux.Handle("POST /account/app/passkey/new/begin", protect(s.appPasskeyBegin(true)))
	mux.Handle("POST /account/app/passkey/finish", protect(s.appPasskeyFinish))
	mux.Handle("POST /account/app/passkey/new/finish", protect(s.appPasskeyFinish))
}

func (s *server) passkeyTicket(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	var req syncpb.PasskeyTicketRequest
	if !readProto(w, r, &req) {
		return
	}
	switch req.GetMode() {
	case modeConfirm:
	case modeAdd:
		if !s.mayChange(w, r, c) {
			return
		}
	default:
		http.Error(w, "unknown mode", http.StatusBadRequest)
		return
	}
	data, _ := json.Marshal(passkeyHandoff{Mode: req.GetMode(), Account: c.Account(), Ticket: "ticket"})
	ticket, err := s.accounts.SaveChallenge(r.Context(), data)
	if err != nil {
		internalError(w, r, err)
		return
	}
	writeProto(w, &syncpb.PasskeyTicket{Ticket: ticket})
}

// appPasskeyPage shows the page with one button for the mode. Browsers want a
// click before a passkey ceremony.
func (s *server) appPasskeyPage(w http.ResponseWriter, r *http.Request) {
	q := r.URL.Query()
	redirect, err := url.Parse(q.Get("redirect_uri"))
	mode := q.Get("mode")
	if s.opts.Passkeys == nil || err != nil || !appRedirectOK(redirect) || q.Get("state") == "" || len(q.Get("code_challenge")) != 43 {
		http.NotFound(w, r)
		return
	}
	h := passkeyHandoff{Mode: mode, App: oidc.AppStart{Redirect: redirect.String(), State: q.Get("state"), Challenge: q.Get("code_challenge")}}
	switch mode {
	case modeSignIn, modeCreate:
	case modeConfirm, modeAdd:
		var ok bool
		if h.Account, ok = s.takeTicket(r, mode, q.Get("ticket")); !ok {
			s.signInError(w, r, "This link expired. Please try again from the app.")
			return
		}
	default:
		http.NotFound(w, r)
		return
	}
	if !s.saveHandoff(w, r, h) {
		return
	}
	render(w, r, "app-passkey.html", page{Title: "Passkey", Next: mode})
}

// takeTicket uses up a ticket from passkeyTicket and returns its account,
// if it is for mode.
func (s *server) takeTicket(r *http.Request, mode, id string) (string, bool) {
	data, err := s.accounts.TakeChallenge(r.Context(), id)
	var ticket passkeyHandoff
	if err == nil {
		err = json.Unmarshal(data, &ticket)
	}
	return ticket.Account, err == nil && ticket.Ticket != "" && ticket.Mode == mode
}

func (s *server) saveHandoff(w http.ResponseWriter, r *http.Request, h passkeyHandoff) bool {
	data, _ := json.Marshal(h)
	id, err := s.accounts.SaveChallenge(r.Context(), data)
	if err != nil {
		internalError(w, r, err)
		return false
	}
	http.SetCookie(w, &http.Cookie{
		Name: appPasskeyCookie, Value: id, Path: "/account/app/passkey",
		MaxAge: int(accounts.ChallengeAge.Seconds()), HttpOnly: true, Secure: true, SameSite: http.SameSiteStrictMode,
	})
	return true
}

// takeHandoff returns the handoff in progress, which each request uses up;
// the next one is saved under a new cookie.
func (s *server) takeHandoff(w http.ResponseWriter, r *http.Request) (passkeyHandoff, bool) {
	var h passkeyHandoff
	c, err := r.Cookie(appPasskeyCookie)
	var data []byte
	if err == nil {
		data, err = s.accounts.TakeChallenge(r.Context(), c.Value)
	}
	if err == nil {
		err = json.Unmarshal(data, &h)
	}
	if err != nil {
		passkeyError(w, "This took too long. Please try again from the app.")
		return h, false
	}
	return h, true
}

func (s *server) appPasskeyBegin(create bool) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) { s.beginAppPasskey(w, r, create) }
}

func (s *server) beginAppPasskey(w http.ResponseWriter, r *http.Request, create bool) {
	h, ok := s.takeHandoff(w, r)
	if !ok {
		return
	}
	if h.Mode == modeSignIn || h.Mode == modeCreate {
		h.Mode = modeSignIn
		if create {
			h.Mode = modeCreate
		}
	}
	options, ok := s.passkeyOptions(w, r, &h)
	if ok && s.saveHandoff(w, r, h) {
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(options)
	}
}

// passkeyOptions begins h's ceremony, keeping it in h.Session, and returns
// the WebAuthn options; on failure it has answered.
func (s *server) passkeyOptions(w http.ResponseWriter, r *http.Request, h *passkeyHandoff) (any, bool) {
	var options any
	var session *webauthn.SessionData
	var err error
	uv := webauthn.WithUserVerification(protocol.VerificationRequired)
	switch h.Mode {
	case modeSignIn:
		options, session, err = s.opts.Passkeys.BeginDiscoverableLogin(uv)
	case modeCreate:
		id := make([]byte, 16)
		_, _ = rand.Read(id)
		id[6] = id[6]&0x0f | 0x40 // UUID version 4
		id[8] = id[8]&0x3f | 0x80 // RFC 4122 variant
		options, session, err = s.opts.Passkeys.BeginRegistration(passkeyUser{id: id}, passkeySelection)
	case modeConfirm, modeAdd:
		var user passkeyUser
		if user, err = s.passkeyUser(r, uuidBytes(h.Account)); err != nil {
			break
		}
		if h.Mode == modeConfirm {
			if len(user.creds) == 0 {
				passkeyError(w, "This account has no passkeys. Confirm with another sign-in method.")
				return nil, false
			}
			options, session, err = s.opts.Passkeys.BeginLogin(user, uv)
			break
		}
		var exclude []protocol.CredentialDescriptor
		for _, c := range user.creds {
			exclude = append(exclude, c.Descriptor())
		}
		options, session, err = s.opts.Passkeys.BeginRegistration(user, passkeySelection, webauthn.WithExclusions(exclude))
	}
	if err != nil {
		internalError(w, r, err)
		return nil, false
	}
	h.Session = session
	return options, true
}

func (s *server) appPasskeyFinish(w http.ResponseWriter, r *http.Request) {
	h, ok := s.takeHandoff(w, r)
	if !ok || h.Session == nil {
		if ok {
			passkeyError(w, "This took too long. Please try again from the app.")
		}
		return
	}
	session := *h.Session
	h.Session = nil
	account, message, err := s.finishAppPasskey(r, h, session)
	if message != "" || err != nil {
		// The page may try again with the same handoff.
		if !s.saveHandoff(w, r, h) {
			return
		}
		if err != nil {
			internalError(w, r, err)
			return
		}
		passkeyError(w, message)
		return
	}
	code, err := s.appCode(r, account, h.App.Challenge)
	if err != nil {
		internalError(w, r, err)
		return
	}
	next, _ := url.Parse(h.App.Redirect)
	q := next.Query()
	q.Set("code", code)
	q.Set("state", h.App.State)
	next.RawQuery = q.Encode()
	http.SetCookie(w, &http.Cookie{Name: appPasskeyCookie, Path: "/account/app/passkey", MaxAge: -1, HttpOnly: true, Secure: true})
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(map[string]string{"next": next.String()})
}

// appCode is a single-use code that proves account to whoever has the PKCE
// verifier for challenge, for POST /v1/auth/code.
func (s *server) appCode(r *http.Request, account, challenge string) (string, error) {
	data, _ := json.Marshal(appChallenge{Account: account, Challenge: challenge})
	return s.accounts.SaveChallenge(r.Context(), data)
}

// finishAppPasskey checks the ceremony and returns the account it proves, or
// a message for the page when the passkey did not work.
func (s *server) finishAppPasskey(r *http.Request, h passkeyHandoff, session webauthn.SessionData) (account, message string, err error) {
	switch h.Mode {
	case modeCreate, modeAdd:
		cred, err := s.opts.Passkeys.FinishRegistration(passkeyUser{id: session.UserID}, session, r)
		if err != nil || len(session.UserID) != 16 {
			slog.WarnContext(r.Context(), "app passkey registration failed", "err", err)
			return "", "Creating the passkey didn't work. Please try again.", nil
		}
		p := accounts.Passkey{
			ID: cred.ID, PublicKey: cred.PublicKey, SignCount: cred.Authenticator.SignCount,
			BackupEligible: cred.Flags.BackupEligible, BackupState: cred.Flags.BackupState,
		}
		account = uuidString(session.UserID)
		if h.Mode == modeCreate {
			_, err = s.accounts.CreatePasskeyAccount(r.Context(), account, p, "", nil)
		} else {
			err = s.accounts.AddPasskey(r.Context(), h.Account, p)
		}
		if errors.Is(err, accounts.ErrTaken) {
			return "", "This passkey is already registered.", nil
		}
		return account, "", err
	default: // signin, confirm
		var cred *webauthn.Credential
		if h.Mode == modeSignIn {
			findUser := func(_, userHandle []byte) (webauthn.User, error) {
				if len(userHandle) != 16 {
					return nil, accounts.ErrNotFound
				}
				return s.passkeyUser(r, userHandle)
			}
			_, cred, err = s.opts.Passkeys.FinishPasskeyLogin(findUser, session, r)
		} else {
			var user passkeyUser
			if user, err = s.passkeyUser(r, uuidBytes(h.Account)); err == nil {
				cred, err = s.opts.Passkeys.FinishLogin(user, session, r)
			}
		}
		if err == nil && cred.Authenticator.CloneWarning {
			err = errors.New("signature counter went backwards; the passkey may have been copied")
		}
		if err != nil {
			slog.WarnContext(r.Context(), "app passkey sign-in failed", "err", err)
			return "", "That passkey isn't registered with this account, or signing in didn't work.", nil
		}
		account, err = s.accounts.PasskeyUsed(r.Context(), accounts.Passkey{
			ID: cred.ID, SignCount: cred.Authenticator.SignCount, BackupState: cred.Flags.BackupState,
		})
		return account, "", err
	}
}
