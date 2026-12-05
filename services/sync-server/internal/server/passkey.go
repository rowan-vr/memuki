package server

import (
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"strings"

	"github.com/go-webauthn/webauthn/protocol"
	"github.com/go-webauthn/webauthn/webauthn"

	"github.com/rowan-vr/memuki/services/sync-server/internal/accounts"
)

// Passkeys must be discoverable (no username) and need user verification.
var passkeySelection = webauthn.WithAuthenticatorSelection(protocol.AuthenticatorSelection{
	ResidentKey: protocol.ResidentKeyRequirementRequired, RequireResidentKey: protocol.ResidentKeyRequired(),
	UserVerification: protocol.VerificationRequired,
})

// passkeyCookie names the passkey ceremony in progress (begin to finish).
const passkeyCookie = "memuki_passkey"

// passkeyUser is an account as WebAuthn sees it. Its user handle is the
// account ID's 16 bytes.
type passkeyUser struct {
	id    []byte
	creds []webauthn.Credential
}

func (u passkeyUser) WebAuthnID() []byte                         { return u.id }
func (u passkeyUser) WebAuthnName() string                       { return "Memuki account" }
func (u passkeyUser) WebAuthnDisplayName() string                { return "Memuki account" }
func (u passkeyUser) WebAuthnCredentials() []webauthn.Credential { return u.creds }

// passkeyUser loads an account's passkeys.
func (s *server) passkeyUser(r *http.Request, id []byte) (passkeyUser, error) {
	passkeys, err := s.accounts.Passkeys(r.Context(), uuidString(id))
	user := passkeyUser{id: id}
	for _, p := range passkeys {
		user.creds = append(user.creds, webauthn.Credential{
			ID: p.ID, PublicKey: p.PublicKey, Authenticator: webauthn.Authenticator{SignCount: p.SignCount},
			Flags: webauthn.CredentialFlags{BackupEligible: p.BackupEligible, BackupState: p.BackupState},
		})
	}
	return user, err
}

func uuidBytes(s string) []byte {
	b, _ := hex.DecodeString(strings.ReplaceAll(s, "-", ""))
	return b
}

func uuidString(b []byte) string {
	return fmt.Sprintf("%x-%x-%x-%x-%x", b[0:4], b[4:6], b[6:8], b[8:10], b[10:16])
}

// passkeyBegin saves a ceremony's session data and sends its options.
func (s *server) passkeyBegin(w http.ResponseWriter, r *http.Request, options any, session *webauthn.SessionData) {
	data, err := json.Marshal(session)
	if err == nil {
		var id string
		if id, err = s.accounts.SaveChallenge(r.Context(), data); err == nil {
			http.SetCookie(w, &http.Cookie{
				Name: passkeyCookie, Value: id, Path: "/account/passkey",
				MaxAge: int(accounts.ChallengeAge.Seconds()), HttpOnly: true, Secure: true, SameSite: http.SameSiteStrictMode,
			})
			w.Header().Set("Content-Type", "application/json")
			err = json.NewEncoder(w).Encode(options)
		}
	}
	if err != nil {
		internalError(w, r, err)
	}
}

// passkeySession takes the ceremony in progress, which can be finished once.
func (s *server) passkeySession(w http.ResponseWriter, r *http.Request) (webauthn.SessionData, bool) {
	var session webauthn.SessionData
	http.SetCookie(w, &http.Cookie{Name: passkeyCookie, Path: "/account/passkey", MaxAge: -1, HttpOnly: true, Secure: true})
	c, err := r.Cookie(passkeyCookie)
	if err != nil {
		passkeyError(w, "This sign-in expired. Please try again.")
		return session, false
	}
	data, err := s.accounts.TakeChallenge(r.Context(), c.Value)
	if errors.Is(err, accounts.ErrNotFound) {
		passkeyError(w, "This sign-in expired. Please try again.")
		return session, false
	}
	if err == nil {
		err = json.Unmarshal(data, &session)
	}
	if err != nil {
		internalError(w, r, err)
		return session, false
	}
	return session, true
}

func passkeyError(w http.ResponseWriter, message string) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusBadRequest)
	_ = json.NewEncoder(w).Encode(map[string]string{"error": message})
}

func (s *server) passkeyRegisterBegin(w http.ResponseWriter, r *http.Request) {
	// The new account's ID, chosen now because the passkey stores it.
	id := make([]byte, 16)
	_, _ = rand.Read(id)
	id[6] = id[6]&0x0f | 0x40 // UUID version 4
	id[8] = id[8]&0x3f | 0x80 // RFC 4122 variant
	options, session, err := s.opts.Passkeys.BeginRegistration(passkeyUser{id: id}, passkeySelection)
	if err != nil {
		internalError(w, r, err)
		return
	}
	s.passkeyBegin(w, r, options, session)
}

func (s *server) passkeyRegisterFinish(w http.ResponseWriter, r *http.Request) {
	session, ok := s.passkeySession(w, r)
	if !ok {
		return
	}
	cred, err := s.opts.Passkeys.FinishRegistration(passkeyUser{id: session.UserID}, session, r)
	if err != nil || len(session.UserID) != 16 {
		slog.WarnContext(r.Context(), "passkey registration failed", "err", err)
		passkeyError(w, "Creating the passkey didn't work. Please try again.")
		return
	}
	signedIn, err := s.accounts.CreatePasskeyAccount(r.Context(), uuidString(session.UserID), accounts.Passkey{
		ID: cred.ID, PublicKey: cred.PublicKey, SignCount: cred.Authenticator.SignCount,
		BackupEligible: cred.Flags.BackupEligible, BackupState: cred.Flags.BackupState,
	}, accounts.KindWeb, nil)
	if errors.Is(err, accounts.ErrTaken) {
		passkeyError(w, "This passkey is already registered. Sign in with it instead.")
		return
	}
	if err != nil {
		internalError(w, r, err)
		return
	}
	setSession(w, signedIn.Refresh, int(accounts.WebSessionAge.Seconds()))
	w.WriteHeader(http.StatusNoContent)
}

func (s *server) passkeyLoginBegin(w http.ResponseWriter, r *http.Request) {
	options, session, err := s.opts.Passkeys.BeginDiscoverableLogin(webauthn.WithUserVerification(protocol.VerificationRequired))
	if err != nil {
		internalError(w, r, err)
		return
	}
	s.passkeyBegin(w, r, options, session)
}

func (s *server) passkeyLoginFinish(w http.ResponseWriter, r *http.Request) {
	session, ok := s.passkeySession(w, r)
	if !ok {
		return
	}
	findUser := func(_, userHandle []byte) (webauthn.User, error) {
		if len(userHandle) != 16 {
			return nil, accounts.ErrNotFound
		}
		return s.passkeyUser(r, userHandle)
	}
	_, cred, err := s.opts.Passkeys.FinishPasskeyLogin(findUser, session, r)
	if err == nil && cred.Authenticator.CloneWarning {
		err = errors.New("signature counter went backwards; the passkey may have been copied")
	}
	if err != nil {
		slog.WarnContext(r.Context(), "passkey sign-in failed", "err", err)
		passkeyError(w, "That passkey isn't registered with this server, or signing in didn't work.")
		return
	}
	signedIn, err := s.accounts.PasskeySignIn(r.Context(), accounts.Passkey{
		ID: cred.ID, SignCount: cred.Authenticator.SignCount, BackupState: cred.Flags.BackupState,
	}, accounts.KindWeb, nil)
	if err != nil {
		internalError(w, r, err)
		return
	}
	setSession(w, signedIn.Refresh, int(accounts.WebSessionAge.Seconds()))
	w.WriteHeader(http.StatusNoContent)
}

// passkeyAccount returns the signed-in session for the add and confirm
// ceremonies; mayChange also requires a recent confirmation.
func (s *server) passkeyAccount(w http.ResponseWriter, r *http.Request, mayChange bool) (accounts.Session, bool) {
	session, err := s.session(r)
	switch {
	case errors.Is(err, accounts.ErrInvalidToken):
		passkeyError(w, "You've been signed out. Please sign in again.")
	case err != nil:
		internalError(w, r, err)
	case mayChange && !recent(session):
		passkeyError(w, notices["confirm-first"])
	default:
		return session, true
	}
	return session, false
}

func (s *server) passkeyAddBegin(w http.ResponseWriter, r *http.Request) {
	signedIn, ok := s.passkeyAccount(w, r, true)
	if !ok {
		return
	}
	user, err := s.passkeyUser(r, uuidBytes(signedIn.Account))
	if err != nil {
		internalError(w, r, err)
		return
	}
	var exclude []protocol.CredentialDescriptor
	for _, c := range user.creds {
		exclude = append(exclude, c.Descriptor())
	}
	options, session, err := s.opts.Passkeys.BeginRegistration(user, passkeySelection, webauthn.WithExclusions(exclude))
	if err != nil {
		internalError(w, r, err)
		return
	}
	s.passkeyBegin(w, r, options, session)
}

func (s *server) passkeyAddFinish(w http.ResponseWriter, r *http.Request) {
	signedIn, ok := s.passkeyAccount(w, r, true)
	if !ok {
		return
	}
	session, ok := s.passkeySession(w, r)
	if !ok {
		return
	}
	if uuidString(session.UserID) != signedIn.Account {
		passkeyError(w, notices["expired"])
		return
	}
	cred, err := s.opts.Passkeys.FinishRegistration(passkeyUser{id: session.UserID}, session, r)
	if err != nil {
		slog.WarnContext(r.Context(), "adding a passkey failed", "err", err)
		passkeyError(w, "Creating the passkey didn't work. Please try again.")
		return
	}
	err = s.accounts.AddPasskey(r.Context(), signedIn.Account, accounts.Passkey{
		ID: cred.ID, PublicKey: cred.PublicKey, SignCount: cred.Authenticator.SignCount,
		BackupEligible: cred.Flags.BackupEligible, BackupState: cred.Flags.BackupState,
	})
	if errors.Is(err, accounts.ErrTaken) {
		passkeyError(w, "This passkey is already registered.")
		return
	}
	if err != nil {
		internalError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *server) passkeyConfirmBegin(w http.ResponseWriter, r *http.Request) {
	signedIn, ok := s.passkeyAccount(w, r, false)
	if !ok {
		return
	}
	user, err := s.passkeyUser(r, uuidBytes(signedIn.Account))
	if err != nil {
		internalError(w, r, err)
		return
	}
	if len(user.creds) == 0 {
		passkeyError(w, "This account has no passkeys. Confirm with another sign-in method.")
		return
	}
	options, session, err := s.opts.Passkeys.BeginLogin(user, webauthn.WithUserVerification(protocol.VerificationRequired))
	if err != nil {
		internalError(w, r, err)
		return
	}
	s.passkeyBegin(w, r, options, session)
}

func (s *server) passkeyConfirmFinish(w http.ResponseWriter, r *http.Request) {
	signedIn, ok := s.passkeyAccount(w, r, false)
	if !ok {
		return
	}
	session, ok := s.passkeySession(w, r)
	if !ok {
		return
	}
	user, err := s.passkeyUser(r, uuidBytes(signedIn.Account))
	if err != nil {
		internalError(w, r, err)
		return
	}
	cred, err := s.opts.Passkeys.FinishLogin(user, session, r)
	if err == nil && cred.Authenticator.CloneWarning {
		err = errors.New("signature counter went backwards; the passkey may have been copied")
	}
	if err != nil {
		slog.WarnContext(r.Context(), "passkey confirmation failed", "err", err)
		passkeyError(w, "That didn't work. Use one of this account's passkeys.")
		return
	}
	if _, err := s.accounts.PasskeyUsed(r.Context(), accounts.Passkey{
		ID: cred.ID, SignCount: cred.Authenticator.SignCount, BackupState: cred.Flags.BackupState,
	}); err != nil {
		internalError(w, r, err)
		return
	}
	if err := s.accounts.Verify(r.Context(), signedIn.Device); err != nil {
		internalError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
