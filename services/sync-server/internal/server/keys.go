package server

import (
	"errors"
	"net/http"

	"github.com/google/uuid"
	"google.golang.org/protobuf/types/known/timestamppb"

	"github.com/rowan-vr/memuki/services/sync-server/internal/accounts"
	"github.com/rowan-vr/memuki/services/sync-server/internal/auth"
	"github.com/rowan-vr/memuki/services/sync-server/internal/syncpb"
)

// maxWrapped bounds a wrapped key or encrypted device name; real ones are
// well under 200 bytes.
const maxWrapped = 1024

// The account's wrapped keys and the encrypted device name. The server
// stores them as the client sends them.
func (s *server) routeKeys(mux *http.ServeMux) {
	mux.HandleFunc("GET /v1/keys", s.authed(s.keySlots))
	mux.HandleFunc("POST /v1/keys", s.authed(s.setUpKeys))
	mux.HandleFunc("PUT /v1/keys/recovery", s.authed(s.replaceRecovery))
	mux.HandleFunc("PUT /v1/keys/passkey", s.authed(s.setPasskeySlot))
	mux.HandleFunc("PUT /v1/collections/{id}/key", s.authed(s.setCollectionKey))
	mux.HandleFunc("PUT /v1/devices/current/name", s.authed(s.nameDevice))
	mux.HandleFunc("PUT /v1/enrollment", s.authed(s.startEnrollment))
	mux.HandleFunc("GET /v1/enrollment", s.authed(s.enrollment))
	mux.HandleFunc("DELETE /v1/enrollment", s.authed(s.endEnrollment))
}

func (s *server) keySlots(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	// Checks the device still exists, as a signed-out device gets no keys.
	if _, err := s.accounts.Verified(r.Context(), c.Account(), c.Device); errors.Is(err, accounts.ErrNotFound) {
		http.Error(w, "sign in again", http.StatusUnauthorized)
		return
	} else if err != nil {
		internalError(w, r, err)
		return
	}
	slots, err := s.accounts.KeySlots(r.Context(), c.Account())
	if err != nil {
		internalError(w, r, err)
		return
	}
	list := &syncpb.KeySlotList{}
	for _, k := range slots {
		list.Slots = append(list.Slots, &syncpb.KeySlot{Id: k.ID, Kind: k.Kind, Wrapped: k.Wrapped, CreatedAt: timestamppb.New(k.Created), PasskeyId: k.PasskeyID})
	}
	writeProto(w, list)
}

// readSlot reads a KeySlot whose wrapped key is present and not too big.
func readSlot(w http.ResponseWriter, r *http.Request) (*syncpb.KeySlot, bool) {
	var slot syncpb.KeySlot
	if !readProto(w, r, &slot) {
		return nil, false
	}
	if n := len(slot.GetWrapped()); n == 0 || n > maxWrapped {
		http.Error(w, "malformed request", http.StatusBadRequest)
		return nil, false
	}
	return &slot, true
}

func readWrapped(w http.ResponseWriter, r *http.Request) ([]byte, bool) {
	slot, ok := readSlot(w, r)
	return slot.GetWrapped(), ok
}

func (s *server) setUpKeys(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	wrapped, ok := readWrapped(w, r)
	if !ok {
		return
	}
	if _, err := s.accounts.Verified(r.Context(), c.Account(), c.Device); errors.Is(err, accounts.ErrNotFound) {
		http.Error(w, "sign in again", http.StatusUnauthorized)
		return
	}
	switch err := s.accounts.SetUpKeys(r.Context(), c.Account(), wrapped); {
	case err == nil:
		s.keySlots(w, r, c)
	case errors.Is(err, accounts.ErrHasKeys):
		http.Error(w, "encryption already set up", http.StatusConflict)
	case errors.Is(err, accounts.ErrNotFound):
		http.Error(w, "sign in again", http.StatusUnauthorized)
	default:
		internalError(w, r, err)
	}
}

func (s *server) replaceRecovery(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	wrapped, ok := readWrapped(w, r)
	if !ok || !s.mayChange(w, r, c) {
		return
	}
	switch err := s.accounts.ReplaceRecovery(r.Context(), c.Account(), wrapped); {
	case err == nil:
		s.keySlots(w, r, c)
	case errors.Is(err, accounts.ErrNotFound):
		http.Error(w, "encryption not set up", http.StatusNotFound)
	default:
		internalError(w, r, err)
	}
}

func (s *server) setPasskeySlot(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	slot, ok := readSlot(w, r)
	if !ok {
		return
	}
	switch err := s.accounts.SetPasskeySlot(r.Context(), c.Account(), slot.GetPasskeyId(), slot.GetWrapped()); {
	case err == nil:
		s.keySlots(w, r, c)
	case errors.Is(err, accounts.ErrNotFound):
		http.Error(w, "no such passkey", http.StatusNotFound)
	default:
		internalError(w, r, err)
	}
}

func (s *server) setCollectionKey(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	var req syncpb.CollectionKey
	if !readProto(w, r, &req) {
		return
	}
	if n := len(req.GetWrappedKey()); n == 0 || n > maxWrapped {
		http.Error(w, "malformed request", http.StatusBadRequest)
		return
	}
	collection, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		http.Error(w, "no such collection", http.StatusNotFound)
		return
	}
	key, err := s.batches.SetKey(r.Context(), c.Account(), c.Device, collection.String(), req.GetWrappedKey())
	if err != nil {
		batchError(w, r, err)
		return
	}
	writeProto(w, &syncpb.CollectionKey{WrappedKey: key})
}

func (s *server) nameDevice(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	var req syncpb.DeviceName
	if !readProto(w, r, &req) {
		return
	}
	if len(req.GetName()) > maxWrapped {
		http.Error(w, "malformed request", http.StatusBadRequest)
		return
	}
	switch err := s.accounts.NameDevice(r.Context(), c.Account(), c.Device, req.GetName()); {
	case err == nil:
		w.WriteHeader(http.StatusNoContent)
	case errors.Is(err, accounts.ErrNotFound):
		http.Error(w, "sign in again", http.StatusUnauthorized)
	default:
		internalError(w, r, err)
	}
}

// signedIn answers 401 when the device has been signed out since its token
// was issued.
func (s *server) signedIn(w http.ResponseWriter, r *http.Request, c *auth.Claims) bool {
	_, err := s.accounts.Verified(r.Context(), c.Account(), c.Device)
	switch {
	case errors.Is(err, accounts.ErrNotFound):
		http.Error(w, "sign in again", http.StatusUnauthorized)
	case err != nil:
		internalError(w, r, err)
	default:
		return true
	}
	return false
}

func (s *server) startEnrollment(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	var req syncpb.Enrollment
	if !readProto(w, r, &req) || !s.signedIn(w, r, c) {
		return
	}
	if n := len(req.GetSealed()); n == 0 || n > maxWrapped {
		http.Error(w, "malformed request", http.StatusBadRequest)
		return
	}
	if err := s.accounts.StartEnrollment(r.Context(), c.Account(), req.GetSealed()); err != nil {
		internalError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}

func (s *server) enrollment(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	if !s.signedIn(w, r, c) {
		return
	}
	sealed, err := s.accounts.Enrollment(r.Context(), c.Account())
	switch {
	case errors.Is(err, accounts.ErrNotFound):
		http.Error(w, "no enrollment in progress", http.StatusNotFound)
	case err != nil:
		internalError(w, r, err)
	default:
		writeProto(w, &syncpb.Enrollment{Sealed: sealed})
	}
}

func (s *server) endEnrollment(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	if !s.signedIn(w, r, c) {
		return
	}
	if err := s.accounts.EndEnrollment(r.Context(), c.Account()); err != nil {
		internalError(w, r, err)
		return
	}
	w.WriteHeader(http.StatusNoContent)
}
