// Package oidc signs users in with OpenID Connect providers: Google,
// Microsoft, Apple, and generic OIDC servers. Only the issuer and subject of
// a verified ID token are kept.
package oidc

import (
	"bytes"
	"context"
	"crypto/ecdsa"
	"crypto/rand"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"regexp"
	"strings"
	"time"

	gooidc "github.com/coreos/go-oidc/v3/oidc"
	"github.com/golang-jwt/jwt/v5"
	"golang.org/x/oauth2"
)

// CallbackPath is where providers send the browser back to.
const CallbackPath = "/account/oidc/callback"

// Identity is who a provider says signed in: its issuer and stable subject ID.
type Identity struct {
	Issuer, Subject string
}

// Provider is one configured sign-in provider.
type Provider struct {
	ID   string // used in URLs
	Name string // shown on the button

	issuer   string
	oauth    oauth2.Config
	verifier *gooidc.IDTokenVerifier
	// checkIssuer replaces the verifier's issuer check where one provider
	// issues tokens under several issuers (Microsoft's tenants).
	checkIssuer  func(iss string, claims map[string]any) bool
	clientSecret func() (string, error) // Apple signs a fresh secret
}

type fileConfig struct {
	Google    *clientConfig   `json:"google"`
	Microsoft *clientConfig   `json:"microsoft"`
	Apple     *appleConfig    `json:"apple"`
	OIDC      []genericConfig `json:"oidc"`
}

type clientConfig struct {
	ClientID     string `json:"client_id"`
	ClientSecret string `json:"client_secret"`
}

type appleConfig struct {
	ClientID string `json:"client_id"`
	TeamID   string `json:"team_id"`
	KeyID    string `json:"key_id"`
	KeyFile  string `json:"key_file"`
}

type genericConfig struct {
	Name         string `json:"name"`
	Issuer       string `json:"issuer"`
	ClientID     string `json:"client_id"`
	ClientSecret string `json:"client_secret"`
}

// Load reads the providers file and discovers each provider's endpoints.
// publicURL is the server's own address, used for the callback URL. No path,
// or a missing file, means no providers.
func Load(ctx context.Context, path, publicURL string) ([]*Provider, error) {
	if path == "" {
		return nil, nil
	}
	data, err := os.ReadFile(path)
	if errors.Is(err, os.ErrNotExist) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	var cfg fileConfig
	dec := json.NewDecoder(bytes.NewReader(data))
	dec.DisallowUnknownFields()
	if err := dec.Decode(&cfg); err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	if publicURL == "" {
		return nil, errors.New("MEMUKI_PUBLIC_URL is not set; providers need it for their callback URL")
	}
	redirect := strings.TrimSuffix(publicURL, "/") + CallbackPath

	var providers []*Provider
	add := func(p *Provider, err error) error {
		if err != nil {
			return err
		}
		for _, other := range providers {
			if other.ID == p.ID {
				return fmt.Errorf("two providers are named %q", p.Name)
			}
		}
		providers = append(providers, p)
		return nil
	}
	if c := cfg.Google; c != nil {
		if err := add(discover(ctx, "google", "Google", "https://accounts.google.com", c.ClientID, c.ClientSecret, redirect, false)); err != nil {
			return nil, err
		}
	}
	if c := cfg.Microsoft; c != nil {
		if err := add(microsoft(ctx, c, redirect)); err != nil {
			return nil, err
		}
	}
	if c := cfg.Apple; c != nil {
		if err := add(apple(ctx, c, redirect)); err != nil {
			return nil, err
		}
	}
	for _, c := range cfg.OIDC {
		if c.Name == "" || c.Issuer == "" {
			return nil, errors.New("every oidc provider needs a name and an issuer")
		}
		if err := add(discover(ctx, slug(c.Name), c.Name, c.Issuer, c.ClientID, c.ClientSecret, redirect, false)); err != nil {
			return nil, err
		}
	}
	return providers, nil
}

var nonWord = regexp.MustCompile(`[^a-z0-9]+`)

func slug(name string) string {
	return strings.Trim(nonWord.ReplaceAllString(strings.ToLower(name), "-"), "-")
}

// discover reads the provider's OpenID configuration. skipIssuerCheck is for
// providers whose tokens carry a varying issuer that is checked separately.
func discover(ctx context.Context, id, name, issuer, clientID, secret, redirect string, skipIssuerCheck bool) (*Provider, error) {
	if clientID == "" {
		return nil, fmt.Errorf("%s: client_id is not set", name)
	}
	op, err := gooidc.NewProvider(ctx, issuer)
	if err != nil {
		return nil, fmt.Errorf("%s: discover %s: %w", name, issuer, err)
	}
	return &Provider{
		ID: id, Name: name, issuer: issuer,
		oauth: oauth2.Config{
			ClientID: clientID, ClientSecret: secret, RedirectURL: redirect,
			Endpoint: op.Endpoint(), Scopes: []string{gooidc.ScopeOpenID},
		},
		verifier: op.Verifier(&gooidc.Config{ClientID: clientID, SkipIssuerCheck: skipIssuerCheck}),
	}, nil
}

// Microsoft's multi-tenant endpoint issues tokens under each user's tenant,
// https://login.microsoftonline.com/{tenant}/v2.0, so the issuer is checked
// against the token's own tenant ID instead of one fixed value.
var microsoftIssuer = regexp.MustCompile(`^https://login\.microsoftonline\.com/([0-9a-f-]{36})/v2\.0$`)

func microsoft(ctx context.Context, c *clientConfig, redirect string) (*Provider, error) {
	ctx = gooidc.InsecureIssuerURLContext(ctx, "https://login.microsoftonline.com/{tenantid}/v2.0")
	p, err := discover(ctx, "microsoft", "Microsoft", "https://login.microsoftonline.com/common/v2.0", c.ClientID, c.ClientSecret, redirect, true)
	if err != nil {
		return nil, err
	}
	p.checkIssuer = microsoftIssuerOK
	return p, nil
}

func microsoftIssuerOK(iss string, claims map[string]any) bool {
	m := microsoftIssuer.FindStringSubmatch(iss)
	return m != nil && claims["tid"] == m[1]
}

func apple(ctx context.Context, c *appleConfig, redirect string) (*Provider, error) {
	pem, err := os.ReadFile(c.KeyFile)
	if err != nil {
		return nil, fmt.Errorf("Apple: key_file: %w", err)
	}
	key, err := jwt.ParseECPrivateKeyFromPEM(pem)
	if err != nil {
		return nil, fmt.Errorf("Apple: key_file: %w", err)
	}
	if c.TeamID == "" || c.KeyID == "" {
		return nil, errors.New("Apple: team_id and key_id are required")
	}
	p, err := discover(ctx, "apple", "Apple", "https://appleid.apple.com", c.ClientID, "", redirect, false)
	if err != nil {
		return nil, err
	}
	// Asking for no scopes lets Apple return with a plain redirect instead of a
	// cross-site form post; the ID token still names the user.
	p.oauth.Scopes = nil
	p.oauth.Endpoint.AuthStyle = oauth2.AuthStyleInParams
	p.clientSecret = func() (string, error) { return appleSecret(c, key, time.Now()) }
	return p, nil
}

// appleSecret is Apple's client secret: a short-lived JWT signed with the
// team's key.
func appleSecret(c *appleConfig, key *ecdsa.PrivateKey, now time.Time) (string, error) {
	t := jwt.NewWithClaims(jwt.SigningMethodES256, jwt.RegisteredClaims{
		Issuer: c.TeamID, Subject: c.ClientID, Audience: jwt.ClaimStrings{"https://appleid.apple.com"},
		IssuedAt: jwt.NewNumericDate(now), ExpiresAt: jwt.NewNumericDate(now.Add(5 * time.Minute)),
	})
	t.Header["kid"] = c.KeyID
	return t.SignedString(key)
}

// Issues reports whether an identity's issuer is this provider.
func (p *Provider) Issues(iss string) bool {
	if p.checkIssuer != nil {
		return microsoftIssuer.MatchString(iss)
	}
	return iss == p.issuer
}

// Start is what a sign-in needs to remember until the provider sends the
// browser back. Intent is what the sign-in is for, such as linking.
type Start struct {
	Provider, Intent, State, Nonce, Verifier string
}

// Begin returns the provider's sign-in URL and the values to keep for the
// callback.
func (p *Provider) Begin(intent string) (string, Start) {
	start := Start{Provider: p.ID, Intent: intent, State: random(), Nonce: random(), Verifier: oauth2.GenerateVerifier()}
	url := p.oauth.AuthCodeURL(start.State, gooidc.Nonce(start.Nonce), oauth2.S256ChallengeOption(start.Verifier))
	return url, start
}

// Finish exchanges the code from the callback and verifies the ID token.
func (p *Provider) Finish(ctx context.Context, code string, start Start) (Identity, error) {
	cfg := p.oauth
	if p.clientSecret != nil {
		secret, err := p.clientSecret()
		if err != nil {
			return Identity{}, err
		}
		cfg.ClientSecret = secret
	}
	token, err := cfg.Exchange(ctx, code, oauth2.VerifierOption(start.Verifier))
	if err != nil {
		return Identity{}, fmt.Errorf("exchange code: %w", err)
	}
	raw, ok := token.Extra("id_token").(string)
	if !ok {
		return Identity{}, errors.New("no ID token in the token response")
	}
	idToken, err := p.verifier.Verify(ctx, raw)
	if err != nil {
		return Identity{}, err
	}
	if idToken.Nonce != start.Nonce {
		return Identity{}, errors.New("ID token nonce does not match")
	}
	if p.checkIssuer != nil {
		var claims map[string]any
		if err := idToken.Claims(&claims); err != nil {
			return Identity{}, err
		}
		if !p.checkIssuer(idToken.Issuer, claims) {
			return Identity{}, fmt.Errorf("unexpected issuer %q", idToken.Issuer)
		}
	}
	if idToken.Subject == "" {
		return Identity{}, errors.New("ID token has no subject")
	}
	return Identity{Issuer: idToken.Issuer, Subject: idToken.Subject}, nil
}

func random() string { return rand.Text() }
