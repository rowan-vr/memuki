// Package auth issues and checks the tokens devices sign in with.
package auth

import (
	"context"
	"crypto/ed25519"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"time"

	"github.com/golang-jwt/jwt/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

// AccessTTL is how long an access token is valid. It is also how long a
// signed-out device can keep syncing, since access tokens are not looked up.
const AccessTTL = 5 * time.Minute

const issuer = "memuki-sync"

// Claims are what an access token says: the account (subject) and device.
type Claims struct {
	jwt.RegisteredClaims
	Device string `json:"dev"`
}

// Account returns the signed-in account's ID.
func (c *Claims) Account() string { return c.Subject }

// Keys signs access tokens with the newest key and verifies them with any.
type Keys struct {
	id      string
	private ed25519.PrivateKey
	public  map[string]ed25519.PublicKey
}

// LoadKeys reads the signing keys, creating the first one on a new server.
func LoadKeys(ctx context.Context, db *pgxpool.Pool) (*Keys, error) {
	_, private, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		return nil, err
	}
	id := make([]byte, 8)
	_, _ = rand.Read(id)
	if _, err := db.Exec(ctx, `INSERT INTO signing_keys (id, private_key)
		SELECT $1, $2 WHERE NOT EXISTS (SELECT 1 FROM signing_keys)`, hex.EncodeToString(id), private.Seed()); err != nil {
		return nil, fmt.Errorf("create signing key: %w", err)
	}

	rows, err := db.Query(ctx, `SELECT id, private_key FROM signing_keys ORDER BY created_at, id`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	keys := &Keys{public: map[string]ed25519.PublicKey{}}
	for rows.Next() {
		var seed []byte
		if err := rows.Scan(&keys.id, &seed); err != nil {
			return nil, err
		}
		keys.private = ed25519.NewKeyFromSeed(seed)
		keys.public[keys.id] = keys.private.Public().(ed25519.PublicKey)
	}
	return keys, rows.Err()
}

// Sign issues an access token for a device of an account.
func (k *Keys) Sign(account, device string, now time.Time) (token string, expires time.Time, err error) {
	expires = now.Add(AccessTTL)
	claims := Claims{
		RegisteredClaims: jwt.RegisteredClaims{
			Issuer:    issuer,
			Subject:   account,
			IssuedAt:  jwt.NewNumericDate(now),
			ExpiresAt: jwt.NewNumericDate(expires),
		},
		Device: device,
	}
	t := jwt.NewWithClaims(jwt.SigningMethodEdDSA, claims)
	t.Header["kid"] = k.id
	token, err = t.SignedString(k.private)
	return token, expires, err
}

// Verify checks an access token's signature, issuer, and expiry.
func (k *Keys) Verify(token string) (*Claims, error) {
	var claims Claims
	_, err := jwt.ParseWithClaims(token, &claims, func(t *jwt.Token) (any, error) {
		id, _ := t.Header["kid"].(string)
		if key, ok := k.public[id]; ok {
			return key, nil
		}
		return nil, errors.New("unknown signing key")
	},
		jwt.WithValidMethods([]string{jwt.SigningMethodEdDSA.Alg()}),
		jwt.WithIssuer(issuer),
		jwt.WithExpirationRequired(),
	)
	if err != nil {
		return nil, err
	}
	if claims.Subject == "" || claims.Device == "" {
		return nil, errors.New("token has no account or device")
	}
	return &claims, nil
}

// NewRefreshToken returns a random refresh token and the hash to store.
func NewRefreshToken() (token string, hash []byte) {
	b := make([]byte, 32)
	_, _ = rand.Read(b)
	token = base64.RawURLEncoding.EncodeToString(b)
	return token, HashToken(token)
}

// HashToken is how refresh tokens are stored and looked up.
func HashToken(token string) []byte {
	h := sha256.Sum256([]byte(token))
	return h[:]
}
