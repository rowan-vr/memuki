package server

import (
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base64"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"net/url"

	"github.com/rowan-vr/memuki/services/sync-server/internal/accounts"
	"github.com/rowan-vr/memuki/services/sync-server/internal/oidc"
	"github.com/rowan-vr/memuki/services/sync-server/internal/syncpb"
)

// intentApp marks a browser sign-in made for an app waiting on a loopback
// address.
const intentApp = "app"

// appChallenge is kept in a challenge row: a nonce the server handed out for
// an app sign-in, or who signed in in the browser (a provider identity, or the
// account of a passkey) waiting for the app to exchange its code.
type appChallenge struct {
	Provider  string
	Identity  *oidc.Identity `json:",omitempty"`
	Account   string         `json:",omitempty"`
	Challenge string         `json:",omitempty"`
}

// proven is who a fresh sign-in from the app proved to be: a provider
// identity, or (with a passkey) an account.
type proven struct {
	Identity *oidc.Identity
	Account  string
}

func (s *server) routeApp(mux *http.ServeMux) {
	mux.HandleFunc("GET /v1/auth/methods", s.authMethods)
	mux.HandleFunc("POST /v1/auth/oidc/nonce", s.oidcNonce)
	mux.HandleFunc("POST /v1/auth/oidc", s.oidcSignIn)
	mux.HandleFunc("POST /v1/auth/code", s.codeSignIn)
	mux.Handle("GET /account/app/{provider}", webHeaders(http.HandlerFunc(s.appBegin)))
}

func (s *server) authMethods(w http.ResponseWriter, _ *http.Request) {
	methods := &syncpb.AuthMethods{}
	for _, p := range s.opts.Providers {
		methods.Providers = append(methods.Providers, &syncpb.AuthProvider{
			Id: p.ID, Name: p.Name, Issuer: p.Issuer(),
			ClientId: p.DesktopClientID, ClientSecret: p.DesktopClientSecret, Native: p.Native(),
			IosClientId: p.IOSClientID, AndroidClientId: p.AndroidClientID, IosNative: p.IOSNative,
		})
	}
	methods.Passkeys = s.opts.Passkeys != nil
	methods.NativePasskeys = methods.Passkeys && s.opts.AppAssociation
	if s.opts.Passkeys != nil {
		methods.PasskeyRpId = s.opts.Passkeys.Config.RPID
	}
	writeProto(w, methods)
}

func (s *server) oidcNonce(w http.ResponseWriter, r *http.Request) {
	// The row's ID is the nonce: random, single use, and gone after
	// ChallengeAge.
	data, _ := json.Marshal(appChallenge{})
	id, err := s.accounts.SaveChallenge(r.Context(), data)
	if err != nil {
		internalError(w, r, err)
		return
	}
	writeProto(w, &syncpb.OidcNonce{Nonce: id})
}

func (s *server) oidcSignIn(w http.ResponseWriter, r *http.Request) {
	var req syncpb.OidcSignInRequest
	if !readProto(w, r, &req) {
		return
	}
	s.appSignIn(w, r, &syncpb.ProviderProof{Provider: req.GetProvider(), IdToken: req.GetIdToken()}, req.GetDeviceName())
}

func (s *server) appSignIn(w http.ResponseWriter, r *http.Request, proof *syncpb.ProviderProof, name []byte) {
	who, ok := s.proofOf(w, r, proof)
	if !ok {
		return
	}
	var session accounts.Session
	var err error
	if who.Identity != nil {
		session, _, err = s.accounts.SignIn(r.Context(), who.Identity.Issuer, who.Identity.Subject, accounts.KindApp, name)
	} else {
		session, err = s.accounts.SignInAccount(r.Context(), who.Account, accounts.KindApp, name)
	}
	if errors.Is(err, accounts.ErrNotFound) {
		http.Error(w, "sign-in failed", http.StatusUnauthorized)
		return
	}
	if err != nil {
		internalError(w, r, err)
		return
	}
	s.writeSession(w, r, session)
}

// proofOf checks a fresh sign-in from the app: an ID token with a nonce this
// server handed out, or a code from a browser sign-in with its PKCE verifier.
// Either can be used once. When it answers false it has already answered the
// request.
func (s *server) proofOf(w http.ResponseWriter, r *http.Request, proof *syncpb.ProviderProof) (proven, bool) {
	who, err := s.checkProof(r, proof)
	if errors.Is(err, errNoProvider) {
		http.Error(w, "no such provider", http.StatusNotFound)
		return who, false
	}
	if err != nil {
		slog.WarnContext(r.Context(), "app sign-in failed", "provider", proof.GetProvider(), "err", err)
		http.Error(w, "sign-in failed", http.StatusUnauthorized)
		return who, false
	}
	return who, true
}

var errNoProvider = errors.New("no such provider")

func (s *server) checkProof(r *http.Request, proof *syncpb.ProviderProof) (proven, error) {
	var c appChallenge
	if proof.GetIdToken() == "" {
		data, err := s.accounts.TakeChallenge(r.Context(), proof.GetCode())
		if err == nil {
			err = json.Unmarshal(data, &c)
		}
		if err != nil {
			return proven{}, err
		}
		if (c.Identity == nil && c.Account == "") || !pkceMatches(proof.GetCodeVerifier(), c.Challenge) {
			return proven{}, errors.New("code or verifier does not match")
		}
		return proven{Identity: c.Identity, Account: c.Account}, nil
	}
	p := s.provider(proof.GetProvider())
	if p == nil {
		return proven{}, errNoProvider
	}
	identity, nonce, err := p.VerifyApp(r.Context(), proof.GetIdToken())
	if err != nil {
		return proven{}, err
	}
	data, err := s.accounts.TakeChallenge(r.Context(), nonce)
	if err == nil && (json.Unmarshal(data, &c) != nil || c.Identity != nil || c.Account != "") {
		err = errors.New("nonce is not a sign-in nonce")
	}
	return proven{Identity: &identity}, err
}

// mobileRedirect is where the Android and iOS apps receive their sign-in
// code: their own URL scheme, per RFC 8252 section 7.1.
const mobileRedirect = "net.memuki.memuki://callback"

// appRedirectOK reports whether an app's sign-in code may be sent to u: an
// http address on this machine, or the mobile apps' scheme.
func appRedirectOK(u *url.URL) bool {
	if u.String() == mobileRedirect {
		return true
	}
	switch u.Hostname() {
	case "127.0.0.1", "::1", "localhost":
		return u.Scheme == "http" && u.Port() != "" && u.User == nil && u.Fragment == ""
	}
	return false
}

// appBegin starts a browser sign-in for an app: the provider sends the
// browser back to the callback, which passes a code to the app's redirect_uri.
func (s *server) appBegin(w http.ResponseWriter, r *http.Request) {
	if r.PathValue("provider") == "passkey" {
		s.appPasskeyPage(w, r)
		return
	}
	q := r.URL.Query()
	p := s.provider(r.PathValue("provider"))
	redirect, err := url.Parse(q.Get("redirect_uri"))
	if p == nil || err != nil || !appRedirectOK(redirect) || q.Get("state") == "" || len(q.Get("code_challenge")) != 43 {
		http.NotFound(w, r)
		return
	}
	url, start := p.Begin(intentApp)
	start.App = &oidc.AppStart{Redirect: redirect.String(), State: q.Get("state"), Challenge: q.Get("code_challenge")}
	setStart(w, start)
	http.Redirect(w, r, url, http.StatusSeeOther)
}

// appCallback keeps the verified identity for the app and sends the browser
// to the app's redirect address with a code for it.
func (s *server) appCallback(w http.ResponseWriter, r *http.Request, p *oidc.Provider, identity oidc.Identity, start oidc.Start) {
	data, _ := json.Marshal(appChallenge{Provider: p.ID, Identity: &identity, Challenge: start.App.Challenge})
	code, err := s.accounts.SaveChallenge(r.Context(), data)
	if err != nil {
		internalError(w, r, err)
		return
	}
	redirect, _ := url.Parse(start.App.Redirect)
	q := redirect.Query()
	q.Set("code", code)
	q.Set("state", start.App.State)
	redirect.RawQuery = q.Encode()
	http.Redirect(w, r, redirect.String(), http.StatusSeeOther)
}

func (s *server) codeSignIn(w http.ResponseWriter, r *http.Request) {
	var req syncpb.CodeSignInRequest
	if !readProto(w, r, &req) {
		return
	}
	s.appSignIn(w, r, &syncpb.ProviderProof{Code: req.GetCode(), CodeVerifier: req.GetCodeVerifier()}, req.GetDeviceName())
}

// pkceMatches checks a PKCE verifier against its S256 challenge.
func pkceMatches(verifier, challenge string) bool {
	sum := sha256.Sum256([]byte(verifier))
	return verifier != "" && subtle.ConstantTimeCompare([]byte(base64.RawURLEncoding.EncodeToString(sum[:])), []byte(challenge)) == 1
}
