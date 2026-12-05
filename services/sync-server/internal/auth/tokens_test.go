package auth

import (
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"testing"
	"time"

	"github.com/golang-jwt/jwt/v5"

	"github.com/rowan-vr/memuki/services/sync-server/internal/dbtest"
)

func newKeys(t *testing.T, id string) *Keys {
	t.Helper()
	pub, priv, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	return &Keys{id: id, private: priv, public: map[string]ed25519.PublicKey{id: pub}}
}

func TestSignAndVerify(t *testing.T) {
	keys := newKeys(t, "k1")
	now := time.Now()
	token, expires, err := keys.Sign("account-1", "device-1", now)
	if err != nil {
		t.Fatal(err)
	}
	if got := expires.Sub(now); got != AccessTTL {
		t.Errorf("expires after %v, want %v", got, AccessTTL)
	}
	claims, err := keys.Verify(token)
	if err != nil {
		t.Fatal(err)
	}
	if claims.Account() != "account-1" || claims.Device != "device-1" {
		t.Errorf("claims = %q/%q", claims.Account(), claims.Device)
	}
}

func TestVerifyRejects(t *testing.T) {
	keys := newKeys(t, "k1")
	valid, _, _ := keys.Sign("a", "d", time.Now())
	expired, _, _ := keys.Sign("a", "d", time.Now().Add(-AccessTTL-time.Minute))
	otherKey, _, _ := newKeys(t, "k1").Sign("a", "d", time.Now())
	unknownKid, _, _ := newKeys(t, "k2").Sign("a", "d", time.Now())
	noDevice, _, _ := keys.Sign("a", "", time.Now())
	hmac, _ := jwt.NewWithClaims(jwt.SigningMethodHS256, Claims{
		RegisteredClaims: jwt.RegisteredClaims{Issuer: issuer, Subject: "a", ExpiresAt: jwt.NewNumericDate(time.Now().Add(time.Minute))},
		Device:           "d",
	}).SignedString([]byte("secret"))
	unsigned, _ := jwt.NewWithClaims(jwt.SigningMethodNone, Claims{
		RegisteredClaims: jwt.RegisteredClaims{Issuer: issuer, Subject: "a", ExpiresAt: jwt.NewNumericDate(time.Now().Add(time.Minute))},
		Device:           "d",
	}).SignedString(jwt.UnsafeAllowNoneSignatureType)

	if _, err := keys.Verify(valid); err != nil {
		t.Fatalf("valid token rejected: %v", err)
	}
	for name, token := range map[string]string{
		"expired": expired, "signed by another key": otherKey, "unknown key ID": unknownKid,
		"no device": noDevice, "HMAC": hmac, "unsigned": unsigned, "garbage": "not.a.token", "empty": "",
	} {
		if _, err := keys.Verify(token); err == nil {
			t.Errorf("%s: accepted", name)
		}
	}
}

func TestRefreshTokens(t *testing.T) {
	a, hashA := NewRefreshToken()
	b, _ := NewRefreshToken()
	if a == b {
		t.Error("two refresh tokens are equal")
	}
	if len(a) < 43 {
		t.Errorf("token %q is shorter than 32 bytes of base64", a)
	}
	if string(HashToken(a)) != string(hashA) {
		t.Error("HashToken does not match the hash returned with the token")
	}
}

func TestLoadKeysCreatesOnceAndVerifiesAcrossLoads(t *testing.T) {
	ctx := context.Background()
	pool := dbtest.Pool(t)
	first, err := LoadKeys(ctx, pool)
	if err != nil {
		t.Fatal(err)
	}
	second, err := LoadKeys(ctx, pool)
	if err != nil {
		t.Fatal(err)
	}
	if first.id != second.id {
		t.Errorf("second load signs with %q, first with %q", second.id, first.id)
	}
	token, _, _ := first.Sign("a", "d", time.Now())
	if _, err := second.Verify(token); err != nil {
		t.Errorf("token from the first load rejected by the second: %v", err)
	}
}
