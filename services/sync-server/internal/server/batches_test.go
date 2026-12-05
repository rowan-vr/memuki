package server

import (
	"bytes"
	"context"
	"net/http"
	"net/http/httptest"
	"net/url"
	"regexp"
	"strings"
	"testing"

	"github.com/google/uuid"
	"google.golang.org/protobuf/proto"

	"github.com/rowan-vr/memuki/services/sync-server/internal/batches"
	"github.com/rowan-vr/memuki/services/sync-server/internal/syncpb"
)

func pushBatch(t *testing.T, h http.Handler, token, collection string, data []byte) *httptest.ResponseRecorder {
	t.Helper()
	return call(t, h, "POST", "/v1/collections/"+collection+"/batches", token,
		&syncpb.PushRequest{BatchId: uuid.NewString(), Data: data})
}

func TestPushPullAndDeleteOverAPI(t *testing.T) {
	h := testServer(t, Options{DevSignIn: true})
	me := devSignIn(t, h).GetAccessToken()
	col := uuid.NewString()
	req := &syncpb.PushRequest{BatchId: uuid.NewString(), Data: []byte("enc")}
	for range 2 { // the retry gets the same number
		res := decode(t, call(t, h, "POST", "/v1/collections/"+col+"/batches", me, req), &syncpb.PushResponse{})
		if res.GetSeq() != 1 {
			t.Errorf("seq %d", res.GetSeq())
		}
	}
	decode(t, pushBatch(t, h, me, col, []byte("more")), &syncpb.PushResponse{})

	page := decode(t, call(t, h, "GET", "/v1/collections/"+col+"/batches", me, nil), &syncpb.BatchPage{})
	if len(page.GetBatches()) != 2 || page.GetMore() || page.GetBatches()[0].GetBatchId() != req.GetBatchId() {
		t.Errorf("pull: %v", page)
	}
	page = decode(t, call(t, h, "GET", "/v1/collections/"+col+"/batches?after=1", me, nil), &syncpb.BatchPage{})
	if len(page.GetBatches()) != 1 || page.GetBatches()[0].GetSeq() != 2 {
		t.Errorf("pull after 1: %v", page)
	}
	list := decode(t, call(t, h, "GET", "/v1/collections", me, nil), &syncpb.CollectionList{})
	if len(list.GetCollections()) != 1 || list.GetCollections()[0].GetBytes() != 7 || list.GetCollections()[0].GetSeq() != 2 {
		t.Errorf("collections: %v", list)
	}

	other := devSignIn(t, h).GetAccessToken()
	if code := pushBatch(t, h, other, col, nil).Code; code != http.StatusNotFound {
		t.Errorf("push to another account's collection: status %d", code)
	}
	if code := call(t, h, "DELETE", "/v1/collections/"+col, other, nil).Code; code != http.StatusNotFound {
		t.Errorf("delete another account's collection: status %d", code)
	}
	if code := call(t, h, "DELETE", "/v1/collections/"+col, me, nil).Code; code != http.StatusNoContent {
		t.Errorf("delete: status %d", code)
	}
	if code := call(t, h, "GET", "/v1/collections/"+col+"/batches", me, nil).Code; code != http.StatusNotFound {
		t.Errorf("pull after delete: status %d", code)
	}
}

func TestBatchRequestsRejected(t *testing.T) {
	h, pool := testServerPool(t, Options{DevSignIn: true, StorageQuotaMB: 2})
	session := devSignIn(t, h)
	me := session.GetAccessToken()
	col := uuid.NewString()
	cases := []struct {
		name, method, path string
		body               proto.Message
		want               int
	}{
		{"push to a bad collection ID", "POST", "/v1/collections/nope/batches", &syncpb.PushRequest{BatchId: uuid.NewString()}, http.StatusNotFound},
		{"push with a bad batch ID", "POST", "/v1/collections/" + col + "/batches", &syncpb.PushRequest{BatchId: "nope"}, http.StatusBadRequest},
		{"pull from a bad collection ID", "GET", "/v1/collections/nope/batches", nil, http.StatusNotFound},
		{"pull after a negative number", "GET", "/v1/collections/" + col + "/batches?after=-1", nil, http.StatusBadRequest},
		{"pull after a word", "GET", "/v1/collections/" + col + "/batches?after=x", nil, http.StatusBadRequest},
		{"delete a bad collection ID", "DELETE", "/v1/collections/nope", nil, http.StatusNotFound},
		{"push without signing in", "POST", "/v1/collections/" + col + "/batches", nil, http.StatusUnauthorized},
	}
	for _, c := range cases {
		token := me
		if c.name == "push without signing in" {
			token = ""
		}
		if code := call(t, h, c.method, c.path, token, c.body).Code; code != c.want {
			t.Errorf("%s: status %d, want %d", c.name, code, c.want)
		}
	}

	path := "/v1/collections/" + col + "/batches"
	garbage := httptest.NewRequest("POST", path, strings.NewReader("\xff\xff"))
	garbage.Header.Set("Authorization", "Bearer "+me)
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, garbage)
	if rec.Code != http.StatusBadRequest {
		t.Errorf("malformed body: status %d", rec.Code)
	}

	if code := pushBatch(t, h, me, col, make([]byte, batches.MaxBatch+1)).Code; code != http.StatusRequestEntityTooLarge {
		t.Errorf("data just over the limit: status %d", code)
	}
	huge := httptest.NewRequest("POST", path, bytes.NewReader(make([]byte, 2*batches.MaxBatch)))
	huge.Header.Set("Authorization", "Bearer "+me)
	rec = httptest.NewRecorder()
	h.ServeHTTP(rec, huge)
	if rec.Code != http.StatusRequestEntityTooLarge {
		t.Errorf("body over the limit: status %d", rec.Code)
	}

	decode(t, pushBatch(t, h, me, col, make([]byte, batches.MaxBatch)), &syncpb.PushResponse{})
	decode(t, pushBatch(t, h, me, col, make([]byte, batches.MaxBatch)), &syncpb.PushResponse{})
	if code := pushBatch(t, h, me, col, []byte("x")).Code; code != http.StatusInsufficientStorage {
		t.Errorf("over quota: status %d", code)
	}

	// A signed-out device is refused at once, while its access token is valid.
	if _, err := pool.Exec(context.Background(), `DELETE FROM devices WHERE id = $1`, session.GetDeviceId()); err != nil {
		t.Fatal(err)
	}
	if code := call(t, h, "GET", "/v1/collections", me, nil).Code; code != http.StatusUnauthorized {
		t.Errorf("signed-out device: status %d", code)
	}

	pool.Close()
	if code := call(t, h, "GET", "/v1/collections", me, nil).Code; code != http.StatusInternalServerError {
		t.Errorf("database down: status %d", code)
	}
}

var accountID = regexp.MustCompile(`Account ID: ([0-9a-f-]{36})`)

func TestAccountPageStorage(t *testing.T) {
	h, pool := testServerPool(t, Options{DevSignIn: true, StorageQuotaMB: 5})
	b := &browser{t: t, h: h}
	b.do("POST", "/account/dev-signin")
	body := b.do("GET", "/account").Body.String()
	m := accountID.FindStringSubmatch(body)
	if m == nil || !strings.Contains(body, "0 bytes of 5.0 MB synced") {
		t.Fatalf("storage section missing:\n%s", body)
	}
	col := uuid.NewString()
	if _, err := pool.Exec(context.Background(), `INSERT INTO collections (id, account_id, bytes) VALUES ($1, $2, 1536)`,
		col, m[1]); err != nil {
		t.Fatal(err)
	}
	body = b.do("GET", "/account").Body.String()
	if !strings.Contains(body, "1.5 KB of 5.0 MB") || !strings.Contains(body, "/account/collections/"+col+"/delete") {
		t.Errorf("collection not listed:\n%s", body)
	}

	if loc := post(b, "/account/collections/nope/delete", nil).Header().Get("Location"); loc != "/account" {
		t.Errorf("bad ID: redirected to %q", loc)
	}
	if loc := post(b, "/account/collections/"+col+"/delete", url.Values{}).Header().Get("Location"); loc != "/account?notice=collection-deleted" {
		t.Errorf("delete: redirected to %q", loc)
	}
	if strings.Contains(b.do("GET", "/account").Body.String(), col) {
		t.Error("deleted collection still listed")
	}

	// Without a recent confirmation, the page offers no delete and refuses one.
	if _, err := pool.Exec(context.Background(), `INSERT INTO collections (id, account_id) VALUES ($1, $2)`, col, m[1]); err != nil {
		t.Fatal(err)
	}
	age(t, pool, b)
	if strings.Contains(b.do("GET", "/account").Body.String(), "/delete\"") {
		t.Error("delete offered without a recent confirmation")
	}
	if loc := post(b, "/account/collections/"+col+"/delete", nil).Header().Get("Location"); loc != "/account?notice=confirm-first" {
		t.Errorf("stale delete: redirected to %q", loc)
	}
}

func TestSize(t *testing.T) {
	for n, want := range map[int64]string{0: "0 bytes", 1023: "1023 bytes", 1024: "1.0 KB", 5 << 30: "5.0 GB", 3 << 50: "3072.0 TB"} {
		if got := size(n); got != want {
			t.Errorf("size(%d) = %q, want %q", n, got, want)
		}
	}
}
