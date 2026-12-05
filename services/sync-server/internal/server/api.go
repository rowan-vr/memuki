package server

import (
	"context"
	"errors"
	"io"
	"log/slog"
	"net/http"
	"strings"
	"time"

	"google.golang.org/protobuf/proto"
	"google.golang.org/protobuf/types/known/timestamppb"

	"github.com/rowan-vr/memuki/services/sync-server/internal/accounts"
	"github.com/rowan-vr/memuki/services/sync-server/internal/auth"
	"github.com/rowan-vr/memuki/services/sync-server/internal/syncpb"
)

// maxRequest bounds request bodies; sign-in messages are tiny.
const maxRequest = 64 << 10

func (s *server) routeAPI(mux *http.ServeMux) {
	if s.opts.DevSignIn {
		mux.HandleFunc("POST /v1/auth/dev", s.devSignIn)
	}
	mux.HandleFunc("POST /v1/auth/refresh", s.refresh)
	mux.HandleFunc("POST /v1/auth/signout", s.authed(s.signOut))
	mux.HandleFunc("GET /v1/devices", s.authed(s.devices))
	mux.HandleFunc("DELETE /v1/devices/{id}", s.authed(s.deleteDevice))
}

// authed runs next with the claims of a valid access token, or answers 401.
func (s *server) authed(next func(http.ResponseWriter, *http.Request, *auth.Claims)) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		token, ok := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
		claims, err := s.keys.Verify(token)
		if !ok || err != nil {
			w.Header().Set("WWW-Authenticate", "Bearer")
			http.Error(w, "sign in again", http.StatusUnauthorized)
			return
		}
		next(w, r, claims)
	}
}

func readProto(w http.ResponseWriter, r *http.Request, m proto.Message) bool {
	body, err := io.ReadAll(http.MaxBytesReader(w, r.Body, maxRequest))
	if err == nil {
		err = proto.Unmarshal(body, m)
	}
	if err != nil {
		http.Error(w, "malformed request", http.StatusBadRequest)
		return false
	}
	return true
}

func internalError(w http.ResponseWriter, r *http.Request, err error) {
	slog.ErrorContext(r.Context(), "request failed", "path", r.URL.Path, "err", err)
	http.Error(w, "internal error", http.StatusInternalServerError)
}

func (s *server) devSignIn(w http.ResponseWriter, r *http.Request) {
	var req syncpb.DevSignInRequest
	if !readProto(w, r, &req) {
		return
	}
	session, err := s.accounts.CreateAccount(r.Context(), accounts.KindApp, req.GetDeviceName())
	if err != nil {
		internalError(w, r, err)
		return
	}
	s.writeSession(w, r, session)
}

func (s *server) refresh(w http.ResponseWriter, r *http.Request) {
	var req syncpb.RefreshRequest
	if !readProto(w, r, &req) {
		return
	}
	session, err := s.accounts.Refresh(r.Context(), req.GetRefreshToken())
	if errors.Is(err, accounts.ErrInvalidToken) {
		http.Error(w, "sign in again", http.StatusUnauthorized)
		return
	}
	if err != nil {
		internalError(w, r, err)
		return
	}
	s.writeSession(w, r, session)
}

func (s *server) writeSession(w http.ResponseWriter, r *http.Request, session accounts.Session) {
	access, expires, err := s.keys.Sign(session.Account, session.Device, time.Now())
	if err != nil {
		internalError(w, r, err)
		return
	}
	writeProto(w, &syncpb.Session{
		AccountId:       session.Account,
		DeviceId:        session.Device,
		AccessToken:     access,
		AccessExpiresAt: timestamppb.New(expires),
		RefreshToken:    session.Refresh,
	})
}

func (s *server) signOut(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	s.removeDevice(w, r, c, c.Device)
}

func (s *server) deleteDevice(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	s.removeDevice(w, r, c, r.PathValue("id"))
}

func (s *server) removeDevice(w http.ResponseWriter, r *http.Request, c *auth.Claims, device string) {
	found, err := s.accounts.SignOut(r.Context(), c.Account(), device)
	switch {
	case err != nil:
		internalError(w, r, err)
	case !found:
		http.Error(w, "no such device", http.StatusNotFound)
	default:
		w.WriteHeader(http.StatusNoContent)
	}
}

func (s *server) devices(w http.ResponseWriter, r *http.Request, c *auth.Claims) {
	list, err := s.deviceList(r.Context(), c.Account(), c.Device)
	if err != nil {
		internalError(w, r, err)
		return
	}
	writeProto(w, list)
}

func (s *server) deviceList(ctx context.Context, account, current string) (*syncpb.DeviceList, error) {
	devices, err := s.accounts.Devices(ctx, account)
	if err != nil {
		return nil, err
	}
	list := &syncpb.DeviceList{}
	for _, d := range devices {
		kind := syncpb.DeviceKind_DEVICE_KIND_APP
		if d.Kind == accounts.KindWeb {
			kind = syncpb.DeviceKind_DEVICE_KIND_WEB
		}
		list.Devices = append(list.Devices, &syncpb.Device{
			Id:         d.ID,
			Kind:       kind,
			Name:       d.Name,
			CreatedAt:  timestamppb.New(d.Created),
			LastSeenAt: timestamppb.New(d.LastSeen),
			Current:    d.ID == current,
		})
	}
	return list, nil
}
