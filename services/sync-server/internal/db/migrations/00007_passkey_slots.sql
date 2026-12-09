-- +goose Up
-- Passkey slots: the data key wrapped with a key from the passkey's WebAuthn
-- PRF output, which only the authenticator can make again. Removing the
-- passkey removes its slot.
ALTER TABLE key_slots DROP CONSTRAINT key_slots_kind_check,
  ADD CONSTRAINT key_slots_kind_check CHECK (kind IN ('recovery', 'passkey')),
  ADD COLUMN passkey_id bytea UNIQUE REFERENCES passkeys (credential_id) ON DELETE CASCADE,
  ADD CONSTRAINT key_slots_passkey CHECK ((kind = 'passkey') = (passkey_id IS NOT NULL));
