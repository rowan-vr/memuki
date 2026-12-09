package server

import (
	"bytes"
	"context"
	"net/http"
	"net/http/httptest"
	"net/url"
	"regexp"
	"strconv"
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

func rawCall(h http.Handler, method, path, token string, body []byte) *httptest.ResponseRecorder {
	req := httptest.NewRequest(method, path, bytes.NewReader(body))
	req.Header.Set("Authorization", "Bearer "+token)
	rec := httptest.NewRecorder()
	h.ServeHTTP(rec, req)
	return rec
}

func TestSnapshotOverAPI(t *testing.T) {
	h := testServer(t, Options{DevSignIn: true})
	me := devSignIn(t, h).GetAccessToken()
	col := uuid.NewString()
	base := "/v1/collections/" + col
	for _, d := range []string{"one", "two", "six"} {
		decode(t, pushBatch(t, h, me, col, []byte(d)), &syncpb.PushResponse{})
	}
	if code := call(t, h, "GET", base+"/snapshot", me, nil).Code; code != http.StatusNotFound {
		t.Errorf("snapshot before any: status %d", code)
	}

	upload := uuid.NewString()
	for i, part := range []string{"sna", "p"} {
		if code := rawCall(h, "PUT", base+"/snapshot/"+upload+"/"+strconv.Itoa(i), me, []byte(part)).Code; code != http.StatusNoContent {
			t.Fatalf("chunk %d: status %d", i, code)
		}
	}
	commit := &syncpb.SnapshotCommit{UploadId: upload, Seq: 2, Chunks: 2}
	if code := call(t, h, "POST", base+"/snapshot", me, commit).Code; code != http.StatusNoContent {
		t.Fatalf("commit: status %d", code)
	}
	if code := call(t, h, "POST", base+"/snapshot", me, commit).Code; code != http.StatusConflict {
		t.Errorf("commit again: status %d", code)
	}

	list := decode(t, call(t, h, "GET", "/v1/collections", me, nil), &syncpb.CollectionList{})
	if c := list.GetCollections()[0]; c.GetSnapshotSeq() != 2 || c.GetSnapshotBytes() != 4 || c.GetBytes() != 3+4 || c.GetEpoch() == 0 {
		t.Errorf("collection: %v", c)
	}
	if code := call(t, h, "GET", base+"/batches?after=0", me, nil).Code; code != http.StatusGone {
		t.Errorf("pull behind the snapshot: status %d", code)
	}
	snap := decode(t, call(t, h, "GET", base+"/snapshot", me, nil), &syncpb.Snapshot{})
	if snap.GetUploadId() != upload || snap.GetSeq() != 2 || snap.GetChunks() != 2 || snap.GetBytes() != 4 {
		t.Errorf("snapshot: %v", snap)
	}
	if rec := call(t, h, "GET", base+"/snapshot/"+upload+"/1", me, nil); rec.Code != http.StatusOK || rec.Body.String() != "p" {
		t.Errorf("chunk: status %d, %q", rec.Code, rec.Body.String())
	}

	cases := []struct {
		name, method, path string
		body               []byte
		want               int
	}{
		{"chunk to a bad collection ID", "PUT", "/v1/collections/nope/snapshot/" + upload + "/0", []byte("x"), http.StatusNotFound},
		{"chunk with a bad upload ID", "PUT", base + "/snapshot/nope/0", []byte("x"), http.StatusNotFound},
		{"chunk with a negative index", "PUT", base + "/snapshot/" + upload + "/-1", []byte("x"), http.StatusNotFound},
		{"chunk past the last index", "PUT", base + "/snapshot/" + upload + "/4096", []byte("x"), http.StatusNotFound},
		{"empty chunk", "PUT", base + "/snapshot/" + uuid.NewString() + "/0", nil, http.StatusBadRequest},
		{"chunk over 1 MiB", "PUT", base + "/snapshot/" + uuid.NewString() + "/0", make([]byte, batches.MaxBatch+1), http.StatusRequestEntityTooLarge},
		{"chunk that isn't there", "GET", base + "/snapshot/" + upload + "/2", nil, http.StatusNotFound},
		{"snapshot of a bad collection ID", "GET", "/v1/collections/nope/snapshot", nil, http.StatusNotFound},
		{"commit to a bad collection ID", "POST", "/v1/collections/nope/snapshot", nil, http.StatusNotFound},
		{"malformed commit", "POST", base + "/snapshot", []byte("\xff\xff"), http.StatusBadRequest},
	}
	for _, c := range cases {
		if code := rawCall(h, c.method, c.path, me, c.body).Code; code != c.want {
			t.Errorf("%s: status %d, want %d", c.name, code, c.want)
		}
	}
	for name, bad := range map[string]*syncpb.SnapshotCommit{
		"bad upload ID": {UploadId: "nope", Seq: 3, Chunks: 1},
		"no seq":        {UploadId: upload, Chunks: 1},
		"no chunks":     {UploadId: upload, Seq: 3},
		"too many":      {UploadId: upload, Seq: 3, Chunks: 5000},
	} {
		if code := call(t, h, "POST", base+"/snapshot", me, bad).Code; code != http.StatusBadRequest {
			t.Errorf("commit with %s: status %d", name, code)
		}
	}
}

func TestMediaOverAPI(t *testing.T) {
	h := testServer(t, Options{DevSignIn: true})
	me := devSignIn(t, h).GetAccessToken()
	col := uuid.NewString()
	decode(t, pushBatch(t, h, me, col, []byte("x")), &syncpb.PushResponse{})
	obj := strings.Repeat("c", 64)
	base := "/v1/collections/" + col + "/media"

	if code := call(t, h, "GET", base+"/"+obj, me, nil).Code; code != http.StatusNotFound {
		t.Errorf("before upload: status %d", code)
	}
	if code := rawCall(h, "PUT", base+"/"+obj+"/1", me, []byte("dia")).Code; code != http.StatusNoContent {
		t.Fatalf("chunk 1: status %d", code)
	}
	o := decode(t, call(t, h, "GET", base+"/"+obj, me, nil), &syncpb.MediaObject{})
	if o.GetCommitted() || len(o.GetStaged()) != 1 || o.GetStaged()[0] != 1 {
		t.Errorf("staged: %v", o)
	}
	if code := call(t, h, "POST", base+"/"+obj, me, &syncpb.MediaCommit{Chunks: 2}).Code; code != http.StatusConflict {
		t.Errorf("commit with a chunk missing: status %d", code)
	}
	if code := rawCall(h, "PUT", base+"/"+obj+"/0", me, []byte("me")).Code; code != http.StatusNoContent {
		t.Fatalf("chunk 0: status %d", code)
	}
	if code := call(t, h, "POST", base+"/"+obj, me, &syncpb.MediaCommit{Chunks: 2}).Code; code != http.StatusNoContent {
		t.Fatalf("commit: status %d", code)
	}
	if o := decode(t, call(t, h, "GET", base+"/"+obj, me, nil), &syncpb.MediaObject{}); !o.GetCommitted() || o.GetChunks() != 2 || o.GetBytes() != 5 {
		t.Errorf("committed: %v", o)
	}
	list := decode(t, call(t, h, "GET", base, me, nil), &syncpb.MediaList{})
	if len(list.GetObjects()) != 1 || list.GetObjects()[0].GetId() != obj || !list.GetObjects()[0].GetCommitted() {
		t.Errorf("list: %v", list)
	}
	if rec := call(t, h, "GET", base+"/"+obj+"/1", me, nil); rec.Code != http.StatusOK || rec.Body.String() != "dia" {
		t.Errorf("chunk: status %d, %q", rec.Code, rec.Body.String())
	}
	cols := decode(t, call(t, h, "GET", "/v1/collections", me, nil), &syncpb.CollectionList{})
	if c := cols.GetCollections()[0]; c.GetMediaBytes() != 5 {
		t.Errorf("collection: %v", c)
	}
	if code := call(t, h, "DELETE", base+"/"+obj, me, nil).Code; code != http.StatusNoContent {
		t.Errorf("delete: status %d", code)
	}
	if code := call(t, h, "DELETE", base+"/"+obj, me, nil).Code; code != http.StatusNotFound {
		t.Errorf("delete again: status %d", code)
	}

	cases := []struct {
		name, method, path string
		body               []byte
		want               int
	}{
		{"chunk with a bad object ID", "PUT", base + "/nope/0", []byte("x"), http.StatusNotFound},
		{"chunk with a negative index", "PUT", base + "/" + obj + "/-1", []byte("x"), http.StatusNotFound},
		{"chunk past the last index", "PUT", base + "/" + obj + "/4096", []byte("x"), http.StatusNotFound},
		{"empty chunk", "PUT", base + "/" + obj + "/0", nil, http.StatusBadRequest},
		{"chunk over 1 MiB", "PUT", base + "/" + obj + "/0", make([]byte, batches.MaxBatch+1), http.StatusRequestEntityTooLarge},
		{"chunk that isn't there", "GET", base + "/" + obj + "/0", nil, http.StatusNotFound},
		{"chunk with a bad index", "GET", base + "/" + obj + "/x", nil, http.StatusNotFound},
		{"list of a bad collection ID", "GET", "/v1/collections/nope/media", nil, http.StatusNotFound},
		{"malformed commit", "POST", base + "/" + obj, []byte("\xff\xff"), http.StatusBadRequest},
	}
	for _, c := range cases {
		if code := rawCall(h, c.method, c.path, me, c.body).Code; code != c.want {
			t.Errorf("%s: status %d, want %d", c.name, code, c.want)
		}
	}
	for name, bad := range map[string]*syncpb.MediaCommit{"no chunks": {}, "too many": {Chunks: 5000}} {
		if code := call(t, h, "POST", base+"/"+obj, me, bad).Code; code != http.StatusBadRequest {
			t.Errorf("commit with %s: status %d", name, code)
		}
	}
}
