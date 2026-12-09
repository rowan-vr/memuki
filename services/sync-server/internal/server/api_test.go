package server

import (
	"bytes"
	"context"
	"io"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/jackc/pgx/v5/pgxpool"
	"google.golang.org/protobuf/proto"

	"github.com/rowan-vr/memuki/services/sync-server/internal/auth"
	"github.com/rowan-vr/memuki/services/sync-server/internal/dbtest"
	"github.com/rowan-vr/memuki/services/sync-server/internal/syncpb"
)

func testServer(t *testing.T, opts Options) http.Handler {
	t.Helper()
	h, _ := testServerPool(t, opts)
	return h
}

func testServerPool(t *testing.T, opts Options) (http.Handler, *pgxpool.Pool) {
	t.Helper()
	pool := dbtest.Pool(t)
	keys, err := auth.LoadKeys(context.Background(), pool)
	if err != nil {
		t.Fatal(err)
	}
	if opts.MediaDir == "" {
		opts.MediaDir = t.TempDir()
	}
	return New(pool, keys, opts), pool
}

// call sends a request with an optional protobuf body and bearer token.
func call(t *testing.T, h http.Handler, method, path, token string, body proto.Message) *httptest.ResponseRecorder {
	t.Helper()
	var reader io.Reader = http.NoBody
	if body != nil {
		b, err := proto.Marshal(body)
		if err != nil {
			t.Fatal(err)
		}
		reader = bytes.NewReader(b)
	}
	req := httptest.NewRequest(method, path, reader)
	if token != "" {
		req.Header.Set("Authorization", "Bearer "+token)
	}
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func decode[M proto.Message](t *testing.T, rec *httptest.ResponseRecorder, m M) M {
	t.Helper()
	if rec.Code != http.StatusOK {
		t.Fatalf("status %d: %s", rec.Code, rec.Body)
	}
	if err := proto.Unmarshal(rec.Body.Bytes(), m); err != nil {
		t.Fatal(err)
	}
	return m
}

func devSignIn(t *testing.T, h http.Handler) *syncpb.Session {
	t.Helper()
	return decode(t, call(t, h, "POST", "/v1/auth/dev", "", &syncpb.DevSignInRequest{DeviceName: []byte("enc")}), &syncpb.Session{})
}

func TestDevSignInOnlyWhenEnabled(t *testing.T) {
	if rec := call(t, testServer(t, Options{}), "POST", "/v1/auth/dev", "", nil); rec.Code == http.StatusOK {
		t.Errorf("dev sign-in available without MEMUKI_DEV_SIGNIN (status %d)", rec.Code)
	}
}

func TestSessionLifecycle(t *testing.T) {
	h := testServer(t, Options{DevSignIn: true})
	session := devSignIn(t, h)
	if session.GetAccessToken() == "" || session.GetRefreshToken() == "" || session.GetAccessExpiresAt() == nil {
		t.Fatalf("incomplete session: %v", session)
	}

	list := decode(t, call(t, h, "GET", "/v1/devices", session.GetAccessToken(), nil), &syncpb.DeviceList{})
	if len(list.GetDevices()) != 1 {
		t.Fatalf("devices = %v", list)
	}
	d := list.GetDevices()[0]
	if d.GetId() != session.GetDeviceId() || !d.GetCurrent() || d.GetKind() != syncpb.DeviceKind_DEVICE_KIND_APP || string(d.GetName()) != "enc" {
		t.Errorf("device = %v", d)
	}

	refreshed := decode(t, call(t, h, "POST", "/v1/auth/refresh", "", &syncpb.RefreshRequest{RefreshToken: session.GetRefreshToken()}), &syncpb.Session{})
	if refreshed.GetRefreshToken() == session.GetRefreshToken() || refreshed.GetDeviceId() != session.GetDeviceId() {
		t.Errorf("refresh = %v", refreshed)
	}
	if rec := call(t, h, "POST", "/v1/auth/refresh", "", &syncpb.RefreshRequest{RefreshToken: session.GetRefreshToken()}); rec.Code != http.StatusUnauthorized {
		t.Errorf("reused refresh token: status %d", rec.Code)
	}
}

func TestSignOutAndDeleteDevice(t *testing.T) {
	h := testServer(t, Options{DevSignIn: true})
	a := devSignIn(t, h)
	b := devSignIn(t, h) // another account

	if rec := call(t, h, "DELETE", "/v1/devices/"+b.GetDeviceId(), a.GetAccessToken(), nil); rec.Code != http.StatusNotFound {
		t.Errorf("deleting another account's device: status %d", rec.Code)
	}
	if rec := call(t, h, "DELETE", "/v1/devices/not-a-uuid", a.GetAccessToken(), nil); rec.Code != http.StatusNotFound {
		t.Errorf("malformed device ID: status %d", rec.Code)
	}
	if rec := call(t, h, "POST", "/v1/auth/signout", b.GetAccessToken(), nil); rec.Code != http.StatusNoContent {
		t.Errorf("sign-out: status %d", rec.Code)
	}
	if rec := call(t, h, "POST", "/v1/auth/refresh", "", &syncpb.RefreshRequest{RefreshToken: b.GetRefreshToken()}); rec.Code != http.StatusUnauthorized {
		t.Errorf("refresh after sign-out: status %d", rec.Code)
	}
	if rec := call(t, h, "DELETE", "/v1/devices/"+a.GetDeviceId(), a.GetAccessToken(), nil); rec.Code != http.StatusNoContent {
		t.Errorf("deleting own device: status %d", rec.Code)
	}
}

func TestAuthRequired(t *testing.T) {
	h := testServer(t, Options{DevSignIn: true})
	for _, token := range []string{"", "garbage"} {
		rec := call(t, h, "GET", "/v1/devices", token, nil)
		if rec.Code != http.StatusUnauthorized || rec.Header().Get("WWW-Authenticate") != "Bearer" {
			t.Errorf("token %q: status %d, WWW-Authenticate %q", token, rec.Code, rec.Header().Get("WWW-Authenticate"))
		}
	}
}

func TestMalformedBody(t *testing.T) {
	h := testServer(t, Options{DevSignIn: true})
	req := httptest.NewRequest("POST", "/v1/auth/refresh", bytes.NewReader([]byte{0xff, 0xff, 0xff}))
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	if rec.Code != http.StatusBadRequest {
		t.Errorf("status %d, want 400", rec.Code)
	}
}
