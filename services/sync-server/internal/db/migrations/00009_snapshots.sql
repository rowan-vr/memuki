-- +goose Up
-- The latest snapshot of a collection: every row as of batch seq, encrypted by
-- the client and uploaded in chunks. Committing it deletes the batches it
-- covers, so a device that is further behind starts from the snapshot.
CREATE TABLE snapshots (
  collection_id uuid PRIMARY KEY REFERENCES collections ON DELETE CASCADE,
  upload_id     uuid NOT NULL,
  seq           bigint NOT NULL,
  chunks        integer NOT NULL,
  bytes         bigint NOT NULL,
  created_at    timestamptz NOT NULL DEFAULT now()
);

-- Chunks of the committed snapshot and of one being uploaded, told apart by
-- upload_id. Starting an upload drops the chunks of an unfinished one.
CREATE TABLE snapshot_chunks (
  collection_id uuid NOT NULL REFERENCES collections ON DELETE CASCADE,
  upload_id     uuid NOT NULL,
  idx           integer NOT NULL CHECK (idx >= 0),
  data          bytea NOT NULL,
  PRIMARY KEY (collection_id, upload_id, idx)
);
