package server

import (
	"context"
	"io"
	"net/http"
	"net/http/httptest"
	"slices"
	"testing"

	"github.com/jackc/pgx/v5/pgxpool"
	"google.golang.org/protobuf/proto"

	"github.com/rowan-vr/memuki/services/sync-server/internal/syncpb"
)

// newRequest is an httptest request that states protocol version 1, as the
// app does.
func newRequest(method, path string, body io.Reader) *http.Request {
	r := httptest.NewRequest(method, path, body)
	r.Header.Set(ProtocolHeader, "1")
	return r
}

// unreachable is a pool whose database cannot be reached; pgxpool connects
// lazily, so handlers that do not touch the database still work.
func unreachable(t *testing.T) *pgxpool.Pool {
	t.Helper()
	pool, err := pgxpool.New(context.Background(), "postgres://memuki@127.0.0.1:1/memuki?connect_timeout=1")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(pool.Close)
	return pool
}

func get(t *testing.T, h http.Handler, path string) *http.Response {
	t.Helper()
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, newRequest(http.MethodGet, path, nil))
	return rec.Result()
}

func TestHealthz(t *testing.T) {
	if res := get(t, New(unreachable(t), nil, Options{}), "/healthz"); res.StatusCode != http.StatusServiceUnavailable {
		t.Errorf("unreachable database: status %d, want 503", res.StatusCode)
	}
}

func TestInfo(t *testing.T) {
	res := get(t, New(unreachable(t), nil, Options{}), "/v1/info")
	if res.StatusCode != http.StatusOK {
		t.Fatalf("status %d, want 200", res.StatusCode)
	}
	if got := res.Header.Get("Content-Type"); got != "application/x-protobuf" {
		t.Errorf("content type %q", got)
	}
	body, _ := io.ReadAll(res.Body)
	var info syncpb.ServerInfo
	if err := proto.Unmarshal(body, &info); err != nil {
		t.Fatal(err)
	}
	if !slices.Equal(info.GetProtocolVersions(), ProtocolVersions) {
		t.Errorf("protocol versions %v, want %v", info.GetProtocolVersions(), ProtocolVersions)
	}
	if info.GetServerVersion() != Version {
		t.Errorf("server version %q, want %q", info.GetServerVersion(), Version)
	}
}

func TestUnknownRouteAndMethod(t *testing.T) {
	h := New(unreachable(t), nil, Options{})
	if res := get(t, h, "/nope"); res.StatusCode != http.StatusNotFound {
		t.Errorf("unknown route: status %d, want 404", res.StatusCode)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, newRequest(http.MethodPost, "/v1/info", nil))
	if rec.Code != http.StatusMethodNotAllowed {
		t.Errorf("POST /v1/info: status %d, want 405", rec.Code)
	}
}

func TestProtocolHeader(t *testing.T) {
	h := New(unreachable(t), nil, Options{})
	for _, tc := range []struct {
		path, header string
		want426      bool
	}{
		{"/v1/auth/methods", "", true},
		{"/v1/auth/methods", "2", true},
		{"/v1/auth/methods", "one", true},
		{"/v1/auth/methods", "1", false},
		{"/v1/info", "", false},
		{"/account", "", false},
	} {
		req := httptest.NewRequest(http.MethodGet, tc.path, nil)
		if tc.header != "" {
			req.Header.Set(ProtocolHeader, tc.header)
		}
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, req)
		if got := rec.Code == http.StatusUpgradeRequired; got != tc.want426 {
			t.Errorf("%s with %q: status %d, want 426: %v", tc.path, tc.header, rec.Code, tc.want426)
			continue
		}
		if !tc.want426 {
			continue
		}
		if got := rec.Header().Get("Content-Type"); got != "application/x-protobuf" {
			t.Errorf("%s with %q: content type %q", tc.path, tc.header, got)
		}
		var info syncpb.ServerInfo
		if err := proto.Unmarshal(rec.Body.Bytes(), &info); err != nil {
			t.Fatal(err)
		}
		if !slices.Equal(info.GetProtocolVersions(), ProtocolVersions) {
			t.Errorf("%s with %q: protocol versions %v", tc.path, tc.header, info.GetProtocolVersions())
		}
	}
}
