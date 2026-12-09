package server

import (
	"bytes"
	"net/http"
	"testing"

	"github.com/google/uuid"

	"github.com/rowan-vr/memuki/services/sync-server/internal/syncpb"
)

func TestKeySlotsOverAPI(t *testing.T) {
	h, pool := testServerPool(t, Options{DevSignIn: true})
	session := devSignIn(t, h)
	me := session.GetAccessToken()
	if got := decode(t, call(t, h, "GET", "/v1/keys", me, nil), &syncpb.KeySlotList{}); len(got.GetSlots()) != 0 {
		t.Fatalf("new account has slots: %v", got)
	}
	slots := decode(t, call(t, h, "POST", "/v1/keys", me, &syncpb.KeySlot{Wrapped: []byte("w1")}), &syncpb.KeySlotList{})
	if len(slots.GetSlots()) != 1 || slots.GetSlots()[0].GetKind() != "recovery" || string(slots.GetSlots()[0].GetWrapped()) != "w1" {
		t.Fatalf("after setup: %v", slots)
	}
	if rec := call(t, h, "POST", "/v1/keys", me, &syncpb.KeySlot{Wrapped: []byte("w2")}); rec.Code != http.StatusConflict {
		t.Errorf("second setup: %d", rec.Code)
	}
	if rec := call(t, h, "POST", "/v1/keys", me, &syncpb.KeySlot{}); rec.Code != http.StatusBadRequest {
		t.Errorf("empty slot: %d", rec.Code)
	}
	// Replacing needs a recent confirmation; a dev sign-in counts as one until it ages.
	if _, err := pool.Exec(t.Context(), `UPDATE devices SET verified_at = now() - interval '1 hour' WHERE account_id = $1`,
		session.GetAccountId()); err != nil {
		t.Fatal(err)
	}
	if rec := call(t, h, "PUT", "/v1/keys/recovery", me, &syncpb.KeySlot{Wrapped: []byte("w3")}); rec.Code != http.StatusForbidden {
		t.Errorf("unconfirmed replace: %d", rec.Code)
	}
	other := devSignIn(t, h).GetAccessToken()
	if rec := call(t, h, "PUT", "/v1/keys/recovery", other, &syncpb.KeySlot{Wrapped: []byte("w3")}); rec.Code != http.StatusNotFound {
		t.Errorf("replace without setup: %d", rec.Code)
	}
	if rec := call(t, h, "GET", "/v1/keys", "", nil); rec.Code != http.StatusUnauthorized {
		t.Errorf("no token: %d", rec.Code)
	}
}

func TestCollectionKeyOverAPI(t *testing.T) {
	h := testServer(t, Options{DevSignIn: true})
	me := devSignIn(t, h).GetAccessToken()
	col := uuid.NewString()
	path := "/v1/collections/" + col + "/key"
	first := decode(t, call(t, h, "PUT", path, me, &syncpb.CollectionKey{WrappedKey: []byte("k1")}), &syncpb.CollectionKey{})
	again := decode(t, call(t, h, "PUT", path, me, &syncpb.CollectionKey{WrappedKey: []byte("k2")}), &syncpb.CollectionKey{})
	if string(first.GetWrappedKey()) != "k1" || string(again.GetWrappedKey()) != "k1" {
		t.Errorf("keys %q %q, want the first both times", first.GetWrappedKey(), again.GetWrappedKey())
	}
	list := decode(t, call(t, h, "GET", "/v1/collections", me, nil), &syncpb.CollectionList{})
	if len(list.GetCollections()) != 1 || !bytes.Equal(list.GetCollections()[0].GetWrappedKey(), []byte("k1")) {
		t.Errorf("list %v", list)
	}
	// A push to the collection keeps its key.
	decode(t, pushBatch(t, h, me, col, []byte("enc")), &syncpb.PushResponse{})
	other := devSignIn(t, h).GetAccessToken()
	if rec := call(t, h, "PUT", path, other, &syncpb.CollectionKey{WrappedKey: []byte("k3")}); rec.Code != http.StatusNotFound {
		t.Errorf("other account: %d", rec.Code)
	}
	if rec := call(t, h, "PUT", "/v1/collections/nope/key", me, &syncpb.CollectionKey{WrappedKey: []byte("k")}); rec.Code != http.StatusNotFound {
		t.Errorf("bad id: %d", rec.Code)
	}
}

func TestNameDevice(t *testing.T) {
	h := testServer(t, Options{DevSignIn: true})
	me := devSignIn(t, h).GetAccessToken()
	if rec := call(t, h, "PUT", "/v1/devices/current/name", me, &syncpb.DeviceName{Name: []byte("sealed")}); rec.Code != http.StatusNoContent {
		t.Fatalf("name: %d %s", rec.Code, rec.Body)
	}
	list := decode(t, call(t, h, "GET", "/v1/devices", me, nil), &syncpb.DeviceList{})
	if string(list.GetDevices()[0].GetName()) != "sealed" {
		t.Errorf("devices %v", list)
	}
	if rec := call(t, h, "PUT", "/v1/devices/current/name", me, &syncpb.DeviceName{Name: make([]byte, 2000)}); rec.Code != http.StatusBadRequest {
		t.Errorf("long name: %d", rec.Code)
	}
}

func TestPasskeySlotOverAPI(t *testing.T) {
	h, pool := testServerPool(t, Options{DevSignIn: true})
	session := devSignIn(t, h)
	me := session.GetAccessToken()
	cred := []byte(uuid.NewString())
	if _, err := pool.Exec(t.Context(), `INSERT INTO passkeys (credential_id, account_id, public_key, backup_eligible, backup_state)
		VALUES ($1, $2, 'pk', true, true)`, cred, session.GetAccountId()); err != nil {
		t.Fatal(err)
	}
	for _, wrapped := range []string{"p1", "p2"} { // the second replaces the first
		slots := decode(t, call(t, h, "PUT", "/v1/keys/passkey", me, &syncpb.KeySlot{PasskeyId: cred, Wrapped: []byte(wrapped)}), &syncpb.KeySlotList{})
		if len(slots.GetSlots()) != 1 || slots.GetSlots()[0].GetKind() != "passkey" ||
			!bytes.Equal(slots.GetSlots()[0].GetPasskeyId(), cred) || string(slots.GetSlots()[0].GetWrapped()) != wrapped {
			t.Fatalf("slots %v", slots)
		}
	}
	other := devSignIn(t, h).GetAccessToken()
	if rec := call(t, h, "PUT", "/v1/keys/passkey", other, &syncpb.KeySlot{PasskeyId: cred, Wrapped: []byte("x")}); rec.Code != http.StatusNotFound {
		t.Errorf("other account's passkey: %d", rec.Code)
	}
	// Removing the passkey removes its slot.
	if _, err := pool.Exec(t.Context(), `DELETE FROM passkeys WHERE credential_id = $1`, cred); err != nil {
		t.Fatal(err)
	}
	if got := decode(t, call(t, h, "GET", "/v1/keys", me, nil), &syncpb.KeySlotList{}); len(got.GetSlots()) != 0 {
		t.Errorf("slot outlived its passkey: %v", got)
	}
}

func TestEnrollmentOverAPI(t *testing.T) {
	h, pool := testServerPool(t, Options{DevSignIn: true})
	session := devSignIn(t, h)
	me := session.GetAccessToken()
	if rec := call(t, h, "GET", "/v1/enrollment", me, nil); rec.Code != http.StatusNotFound {
		t.Fatalf("before: %d", rec.Code)
	}
	for _, sealed := range []string{"e1", "e2"} { // the second replaces the first
		if rec := call(t, h, "PUT", "/v1/enrollment", me, &syncpb.Enrollment{Sealed: []byte(sealed)}); rec.Code != http.StatusNoContent {
			t.Fatalf("start: %d %s", rec.Code, rec.Body)
		}
	}
	if got := decode(t, call(t, h, "GET", "/v1/enrollment", me, nil), &syncpb.Enrollment{}); string(got.GetSealed()) != "e2" {
		t.Errorf("sealed %q", got.GetSealed())
	}
	// Another account sees none.
	other := devSignIn(t, h).GetAccessToken()
	if rec := call(t, h, "GET", "/v1/enrollment", other, nil); rec.Code != http.StatusNotFound {
		t.Errorf("other account: %d", rec.Code)
	}
	if rec := call(t, h, "PUT", "/v1/enrollment", me, &syncpb.Enrollment{}); rec.Code != http.StatusBadRequest {
		t.Errorf("empty: %d", rec.Code)
	}
	// Five minutes on, it is gone.
	if _, err := pool.Exec(t.Context(), `UPDATE enrollments SET created_at = now() - interval '6 minutes' WHERE account_id = $1`,
		session.GetAccountId()); err != nil {
		t.Fatal(err)
	}
	if rec := call(t, h, "GET", "/v1/enrollment", me, nil); rec.Code != http.StatusNotFound {
		t.Errorf("expired: %d", rec.Code)
	}
	call(t, h, "PUT", "/v1/enrollment", me, &syncpb.Enrollment{Sealed: []byte("e3")})
	if rec := call(t, h, "DELETE", "/v1/enrollment", me, nil); rec.Code != http.StatusNoContent {
		t.Errorf("end: %d", rec.Code)
	}
	if rec := call(t, h, "GET", "/v1/enrollment", me, nil); rec.Code != http.StatusNotFound {
		t.Errorf("after end: %d", rec.Code)
	}
	// A signed-out device can't reach it.
	call(t, h, "POST", "/v1/auth/signout", me, nil)
	if rec := call(t, h, "GET", "/v1/enrollment", me, nil); rec.Code != http.StatusUnauthorized {
		t.Errorf("signed out: %d", rec.Code)
	}
}
