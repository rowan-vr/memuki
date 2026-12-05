-- +goose Up
-- A synced collection. Its ID is made by the client; the first push claims it
-- for the account, and only that account can reach it. seq is the number given
-- to its latest batch, and bytes the size of its batches.
CREATE TABLE collections (
  id         uuid PRIMARY KEY,
  account_id uuid NOT NULL REFERENCES accounts ON DELETE CASCADE,
  seq        bigint NOT NULL DEFAULT 0,
  bytes      bigint NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX collections_account ON collections (account_id);

-- Change batches, encrypted by the client and never read by the server. The
-- client's batch ID makes a retried push land once; seq orders the batches of a
-- collection without gaps, so a client pulls everything after the last it saw.
CREATE TABLE batches (
  collection_id uuid NOT NULL REFERENCES collections ON DELETE CASCADE,
  seq           bigint NOT NULL,
  id            uuid NOT NULL,
  data          bytea NOT NULL,
  created_at    timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (collection_id, seq),
  UNIQUE (collection_id, id)
);

-- How much an account may sync, in MiB, set by the server's admin. NULL uses
-- the server's default (MEMUKI_STORAGE_QUOTA_MB); 0 means no limit.
ALTER TABLE accounts ADD COLUMN storage_quota_mb bigint CHECK (storage_quota_mb >= 0);
