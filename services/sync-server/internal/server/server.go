// Package server serves the sync server's HTTP API and account page.
package server

import (
	"net/http"
	"slices"
	"strconv"
	"strings"

	"github.com/go-webauthn/webauthn/webauthn"
	"github.com/jackc/pgx/v5/pgxpool"
	"google.golang.org/protobuf/proto"

	"github.com/rowan-vr/memuki/services/sync-server/internal/accounts"
	"github.com/rowan-vr/memuki/services/sync-server/internal/auth"
	"github.com/rowan-vr/memuki/services/sync-server/internal/batches"
	"github.com/rowan-vr/memuki/services/sync-server/internal/oidc"
	"github.com/rowan-vr/memuki/services/sync-server/internal/syncpb"
)

// Version is the server's release version, set at build time with
// -ldflags "-X github.com/rowan-vr/memuki/services/sync-server/internal/server.Version=1.2.3".
var Version = "dev"

// ProtocolVersions lists the sync protocol versions this server accepts,
// oldest first.
var ProtocolVersions = []uint32{1}

// ProtocolHeader names the request header in which clients state the sync
// protocol version they speak.
const ProtocolHeader = "Memuki-Protocol"

// Options are server settings from the environment.
type Options struct {
	// DevSignIn allows creating accounts without a sign-in provider, for
	// development and tests only.
	DevSignIn bool
	// Providers are the sign-in providers on the account page.
	Providers []*oidc.Provider
	// Passkeys enables passkey sign-in; nil turns it off.
	Passkeys *webauthn.WebAuthn
	// AppAssociation lets the official app use the passkeys through the
	// system passkey API: the server serves the association files and the
	// native ceremony. Passkeys must then accept AppOrigins.
	AppAssociation bool
	// StorageQuotaMB is how much an account may sync, in MiB, unless the
	// account has its own quota; 0 means no limit.
	StorageQuotaMB int64
	// MediaDir is where media files are kept.
	MediaDir string
}

type server struct {
	db       *pgxpool.Pool
	keys     *auth.Keys
	accounts *accounts.Store
	batches  *batches.Store
	opts     Options
}

// New returns the server's HTTP handler.
func New(db *pgxpool.Pool, keys *auth.Keys, opts Options) http.Handler {
	s := &server{db: db, keys: keys, accounts: accounts.NewStore(db), batches: batches.NewStore(db, opts.StorageQuotaMB, opts.MediaDir), opts: opts}
	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", s.healthz)
	mux.HandleFunc("GET /v1/info", s.info)
	s.routeAPI(mux)
	s.routeApp(mux)
	s.routeAccountAPI(mux)
	s.routeAppPasskey(mux)
	s.routeNativePasskey(mux)
	s.routeBatches(mux)
	s.routeKeys(mux)
	s.routeWeb(mux)
	return checkProtocol(mux)
}

// checkProtocol answers 426 with the server's ServerInfo to API requests whose
// protocol version is missing or not one the server accepts. GET /v1/info
// stays open so a client can find out what to do; browser pages under
// /account never send the header.
func checkProtocol(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if strings.HasPrefix(r.URL.Path, "/v1/") && r.URL.Path != "/v1/info" {
			v, err := strconv.ParseUint(r.Header.Get(ProtocolHeader), 10, 32)
			if err != nil || !slices.Contains(ProtocolVersions, uint32(v)) {
				w.Header().Set("Content-Type", "application/x-protobuf")
				w.WriteHeader(http.StatusUpgradeRequired)
				writeProto(w, &syncpb.ServerInfo{ProtocolVersions: ProtocolVersions, ServerVersion: Version})
				return
			}
		}
		next.ServeHTTP(w, r)
	})
}

func (s *server) healthz(w http.ResponseWriter, r *http.Request) {
	if err := s.db.Ping(r.Context()); err != nil {
		http.Error(w, "database unavailable", http.StatusServiceUnavailable)
		return
	}
	_, _ = w.Write([]byte("ok\n"))
}

func (s *server) info(w http.ResponseWriter, _ *http.Request) {
	writeProto(w, &syncpb.ServerInfo{ProtocolVersions: ProtocolVersions, ServerVersion: Version})
}

func writeProto(w http.ResponseWriter, m proto.Message) {
	body, err := proto.Marshal(m)
	if err != nil {
		http.Error(w, err.Error(), http.StatusInternalServerError)
		return
	}
	w.Header().Set("Content-Type", "application/x-protobuf")
	_, _ = w.Write(body)
}
