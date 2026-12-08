-- +goose Up
-- The account's data key, wrapped once for each way to unlock it (a slot). The
-- server never sees it unwrapped. An account has at most one recovery slot.
CREATE TABLE key_slots (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account_id uuid NOT NULL REFERENCES accounts ON DELETE CASCADE,
  kind       text NOT NULL CHECK (kind IN ('recovery')),
  wrapped    bytea NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX key_slots_recovery ON key_slots (account_id) WHERE kind = 'recovery';

-- A collection's own key, wrapped by the data key. The first device to sync
-- the collection sets it; it never changes after that.
ALTER TABLE collections ADD COLUMN wrapped_key bytea;
