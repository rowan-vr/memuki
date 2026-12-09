package server

import (
	"encoding/base64"
	"errors"
	"log/slog"
	"net/http"
	"strings"
	"time"

	"google.golang.org/protobuf/types/known/timestamppb"

	"github.com/rowan-vr/memuki/services/sync-server/internal/accounts"
	"github.com/rowan-vr/memuki/services/sync-server/internal/auth"
	"github.com/rowan-vr/memuki/services/sync-server/internal/syncpb"
)

// The app's account settings: the same changes as the account page, under
// the same rule that the device confirmed it's the owner in the last
// VerifyAge.
func (s *server) routeAccountAPI(mux *http.ServeMux) {
	mux.HandleFunc("GET /v1/account", s.authed(s.accountInfo))
	mux.HandleFunc("POST /v1/account/confirm", s.authed(s.confirmApp))
	mux.HandleFunc("POST /v1/account/methods", s.authed(s.linkApp))
	mux.HandleFunc("DELETE /v1/account/methods/{id}", s.authed(s.unlinkApp))
	mux.HandleFunc("DELETE /v1/account", s.authed(s.deleteAccountApp))
}

func (s *server) accountInfo(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	verified, err := s.accounts.Verified(r.Context(), c.Account(), c.Device)
	if errors.Is(err, accounts.ErrNotFound) {
		http.Error(w, "sign in again", http.StatusUnauthorized)
		return
	}
	if err != nil {
		internalError(w, r, err)
		return
	}
	methods, err := s.methods(r, c.Account())
	if err != nil {
		internalError(w, r, err)
		return
	}
	used, quota, err := s.batches.Usage(r.Context(), c.Account())
	if err != nil {
		internalError(w, r, err)
		return
	}
	info := &syncpb.AccountInfo{
		StorageUsed: uint64(used), StorageQuota: uint64(quota),
		VerifiedUntil: timestamppb.New(verified.Add(VerifyAge)),
	}
	for _, m := range methods {
		pb := &syncpb.SignInMethod{Name: m.Name, Passkey: m.Kind == "passkey", CreatedAt: timestamppb.New(m.Created)}
		if m.Kind == "passkey" {
			pb.Id = "passkey:" + m.PasskeyID
			pb.LastUsedAt = timestamppb.New(*m.LastUsed)
		} else {
			pb.Id = "identity:" + base64.RawURLEncoding.EncodeToString([]byte(m.Issuer+"\n"+m.Subject))
		}
		info.Methods = append(info.Methods, pb)
	}
	writeProto(w, info)
}

// mayChange reports whether the device confirmed it's the owner recently;
// otherwise it answers 403.
func (s *server) mayChange(w http.ResponseWriter, r *http.Request, c *auth.Claims) bool {
	verified, err := s.accounts.Verified(r.Context(), c.Account(), c.Device)
	switch {
	case errors.Is(err, accounts.ErrNotFound):
		http.Error(w, "sign in again", http.StatusUnauthorized)
	case err != nil:
		internalError(w, r, err)
	case time.Since(verified) >= VerifyAge:
		http.Error(w, "confirm it's you first", http.StatusForbidden)
	default:
		return true
	}
	return false
}

func (s *server) confirmApp(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	var proof syncpb.ProviderProof
	if !readProto(w, r, &proof) {
		return
	}
	who, ok := s.proofOf(w, r, &proof)
	if !ok {
		return
	}
	owner, err := who.Account, error(nil)
	if who.Identity != nil {
		owner, err = s.accounts.IdentityAccount(r.Context(), who.Identity.Issuer, who.Identity.Subject)
	}
	if errors.Is(err, accounts.ErrNotFound) || (err == nil && owner != c.Account()) {
		http.Error(w, "not one of this account's sign-in methods", http.StatusForbidden)
		return
	}
	if err == nil {
		err = s.accounts.Verify(r.Context(), c.Device)
	}
	if err != nil {
		internalError(w, r, err)
		return
	}
	s.accountInfo(w, r, c)
}

func (s *server) linkApp(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	var proof syncpb.ProviderProof
	if !readProto(w, r, &proof) || !s.mayChange(w, r, c) {
		return
	}
	who, ok := s.proofOf(w, r, &proof)
	if !ok {
		return
	}
	if who.Identity == nil {
		// Passkeys are added in the browser with a ticket.
		http.Error(w, "not a provider sign-in", http.StatusBadRequest)
		return
	}
	err := s.accounts.LinkIdentity(r.Context(), c.Account(), who.Identity.Issuer, who.Identity.Subject)
	if errors.Is(err, accounts.ErrTaken) {
		http.Error(w, "used by another account", http.StatusConflict)
		return
	}
	if err != nil {
		internalError(w, r, err)
		return
	}
	s.accountInfo(w, r, c)
}

func (s *server) unlinkApp(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	if !s.mayChange(w, r, c) {
		return
	}
	kind, value, _ := strings.Cut(r.PathValue("id"), ":")
	raw, decodeErr := base64.RawURLEncoding.DecodeString(value)
	err := accounts.ErrNotFound
	switch {
	case decodeErr != nil:
	case kind == "passkey":
		err = s.accounts.RemovePasskey(r.Context(), c.Account(), raw)
	case kind == "identity":
		if issuer, subject, ok := strings.Cut(string(raw), "\n"); ok {
			err = s.accounts.UnlinkIdentity(r.Context(), c.Account(), issuer, subject)
		}
	}
	switch {
	case err == nil:
		s.accountInfo(w, r, c)
	case errors.Is(err, accounts.ErrLastMethod):
		http.Error(w, "the account's only sign-in method", http.StatusConflict)
	case errors.Is(err, accounts.ErrNotFound):
		http.Error(w, "no such sign-in method", http.StatusNotFound)
	default:
		internalError(w, r, err)
	}
}

func (s *server) deleteAccountApp(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	if !s.mayChange(w, r, c) {
		return
	}
	if err := s.accounts.DeleteAccount(r.Context(), c.Account()); err != nil {
		internalError(w, r, err)
		return
	}
	s.sweepMedia(r)
	w.WriteHeader(http.StatusNoContent)
}

// sweepMedia removes the media files of a deleted account's collections. The
// account is gone either way; files left by a failure here go at the next
// start.
//
// shortcut: reads every collection directory; collect the account's
// collections before deleting it if the media directory grows large.
func (s *server) sweepMedia(r *http.Request) {
	if err := s.batches.SweepMedia(r.Context()); err != nil {
		slog.ErrorContext(r.Context(), "removing media of a deleted account", "err", err)
	}
}
