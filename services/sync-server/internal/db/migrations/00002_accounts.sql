-- +goose Up
-- An account is a random ID; sign-in methods and devices hang off it. The server
-- stores no email or name (see docs/ARCHITECTURE.md, "Accounts and encryption").
CREATE TABLE accounts (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at timestamptz NOT NULL DEFAULT now()
);

-- OAuth and OIDC sign-ins: only the issuer and the provider's stable subject ID.
CREATE TABLE identities (
  issuer     text NOT NULL,
  subject    text NOT NULL,
  account_id uuid NOT NULL REFERENCES accounts ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (issuer, subject)
);
CREATE INDEX identities_account ON identities (account_id);

-- One row per signed-in app or browser. The name is encrypted by the client.
CREATE TABLE devices (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account_id   uuid NOT NULL REFERENCES accounts ON DELETE CASCADE,
  kind         text NOT NULL CHECK (kind IN ('app', 'web')),
  name         bytea,
  created_at   timestamptz NOT NULL DEFAULT now(),
  last_seen_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX devices_account ON devices (account_id);

-- Refresh tokens are stored as SHA-256 hashes and replaced on every use. A used
-- token is kept so that its reuse can be detected; reuse revokes the device.
CREATE TABLE refresh_tokens (
  hash       bytea PRIMARY KEY,
  device_id  uuid NOT NULL REFERENCES devices ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  used_at    timestamptz
);
CREATE INDEX refresh_tokens_device ON refresh_tokens (device_id);

-- Ed25519 keys that sign access tokens, generated on first start. The newest
-- signs; older ones still verify until their tokens have expired.
CREATE TABLE signing_keys (
  id          text PRIMARY KEY,
  private_key bytea NOT NULL,
  created_at  timestamptz NOT NULL DEFAULT now()
);
