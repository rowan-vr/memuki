-- +goose Up
-- Passkeys: the credential ID and public key, plus what WebAuthn needs to check
-- later sign-ins (signature counter, backup flags). The user handle a passkey
-- carries is the account ID.
CREATE TABLE passkeys (
  credential_id  bytea PRIMARY KEY,
  account_id     uuid NOT NULL REFERENCES accounts ON DELETE CASCADE,
  public_key     bytea NOT NULL,
  sign_count     bigint NOT NULL DEFAULT 0,
  backup_eligible boolean NOT NULL,
  backup_state   boolean NOT NULL,
  created_at     timestamptz NOT NULL DEFAULT now(),
  last_used_at   timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX passkeys_account ON passkeys (account_id);

-- A passkey ceremony's challenge, kept from begin to finish and used once.
CREATE TABLE webauthn_sessions (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  data       bytea NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
