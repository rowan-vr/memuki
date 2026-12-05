package server

import (
	"context"
	"errors"
	"io"
	"net/http"
	"net/http/httptest"
	"slices"
	"testing"

	"google.golang.org/protobuf/proto"

	"github.com/rowan-vr/memuki/services/sync-server/internal/syncpb"
)

type fakeDB struct{ err error }

func (f fakeDB) Ping(context.Context) error { return f.err }

func get(t *testing.T, h http.Handler, path string) *http.Response {
	t.Helper()
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, path, nil))
	return rec.Result()
}

func TestHealthz(t *testing.T) {
	if res := get(t, New(fakeDB{}), "/healthz"); res.StatusCode != http.StatusOK {
		t.Errorf("reachable database: status %d, want 200", res.StatusCode)
	}
	if res := get(t, New(fakeDB{err: errors.New("down")}), "/healthz"); res.StatusCode != http.StatusServiceUnavailable {
		t.Errorf("unreachable database: status %d, want 503", res.StatusCode)
	}
}

func TestInfo(t *testing.T) {
	res := get(t, New(fakeDB{}), "/v1/info")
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
}

func TestUnknownRouteAndMethod(t *testing.T) {
	h := New(fakeDB{})
	if res := get(t, h, "/nope"); res.StatusCode != http.StatusNotFound {
		t.Errorf("unknown route: status %d, want 404", res.StatusCode)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, httptest.NewRequest(http.MethodPost, "/v1/info", nil))
	if rec.Code != http.StatusMethodNotAllowed {
		t.Errorf("POST /v1/info: status %d, want 405", rec.Code)
	}
}
