// Package oidctest runs a fake OpenID Connect provider for tests.
package oidctest

import (
	"crypto/rand"
	"crypto/rsa"
	"encoding/base64"
	"encoding/json"
	"math/big"
	"net/http"
	"net/http/httptest"
	"sync"
	"testing"
	"time"

	"github.com/golang-jwt/jwt/v5"
)

// Provider is a fake OIDC provider. Its token endpoint answers any code with
// an ID token built from Claims; tests change Claims to break the token.
type Provider struct {
	*httptest.Server
	ClientID string
	Key      *rsa.PrivateKey

	mu       sync.Mutex
	claims   jwt.MapClaims
	verifier string // the PKCE verifier from the last token request
	noToken  bool
}

// New starts a fake provider whose ID tokens are for clientID and subject.
func New(t *testing.T, clientID, subject string) *Provider {
	t.Helper()
	key, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatal(err)
	}
	p := &Provider{ClientID: clientID, Key: key}
	mux := http.NewServeMux()
	p.Server = httptest.NewServer(mux)
	t.Cleanup(p.Close)
	p.claims = jwt.MapClaims{"iss": p.URL, "aud": clientID, "sub": subject}

	mux.HandleFunc("GET /.well-known/openid-configuration", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, map[string]any{
			"issuer":                                p.URL,
			"authorization_endpoint":                p.URL + "/authorize",
			"token_endpoint":                        p.URL + "/token",
			"jwks_uri":                              p.URL + "/jwks",
			"id_token_signing_alg_values_supported": []string{"RS256"},
		})
	})
	mux.HandleFunc("GET /jwks", func(w http.ResponseWriter, r *http.Request) {
		writeJSON(w, map[string]any{"keys": []any{map[string]any{
			"kty": "RSA", "alg": "RS256", "use": "sig", "kid": "test",
			"n": b64(key.N.Bytes()), "e": b64(big.NewInt(int64(key.E)).Bytes()),
		}}})
	})
	mux.HandleFunc("POST /token", func(w http.ResponseWriter, r *http.Request) {
		_ = r.ParseForm()
		p.mu.Lock()
		defer p.mu.Unlock()
		p.verifier = r.PostForm.Get("code_verifier")
		body := map[string]any{"access_token": "at", "token_type": "Bearer", "expires_in": 3600}
		if !p.noToken {
			body["id_token"] = p.sign(p.claims)
		}
		writeJSON(w, body)
	})
	return p
}

// SetClaim changes a claim of the ID tokens issued from now on.
func (p *Provider) SetClaim(name string, value any) {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.claims[name] = value
}

// OmitIDToken makes the token endpoint answer without an ID token.
func (p *Provider) OmitIDToken() {
	p.mu.Lock()
	defer p.mu.Unlock()
	p.noToken = true
}

// Verifier returns the PKCE verifier sent with the last token request.
func (p *Provider) Verifier() string {
	p.mu.Lock()
	defer p.mu.Unlock()
	return p.verifier
}

// IDToken signs an ID token with the provider's claims, changed by extra:
// one an app got from the provider itself.
func (p *Provider) IDToken(extra jwt.MapClaims) string {
	p.mu.Lock()
	defer p.mu.Unlock()
	c := jwt.MapClaims{}
	for k, v := range p.claims {
		c[k] = v
	}
	for k, v := range extra {
		c[k] = v
	}
	return p.sign(c)
}

func (p *Provider) sign(claims jwt.MapClaims) string {
	now := time.Now()
	c := jwt.MapClaims{"iat": now.Unix(), "exp": now.Add(time.Hour).Unix()}
	for k, v := range claims {
		c[k] = v
	}
	t := jwt.NewWithClaims(jwt.SigningMethodRS256, c)
	t.Header["kid"] = "test"
	s, _ := t.SignedString(p.Key)
	return s
}

func b64(b []byte) string { return base64.RawURLEncoding.EncodeToString(b) }

func writeJSON(w http.ResponseWriter, v any) {
	w.Header().Set("Content-Type", "application/json")
	_ = json.NewEncoder(w).Encode(v)
}
