-- +goose Up
-- Media files of a collection, encrypted by the client in chunks. The chunks
-- themselves are files under the media directory
-- (<dir>/<collection>/<object>/<idx>); these rows say which exist, so deleting a
-- collection or account drops them with it and the files are removed after.
CREATE TABLE media_objects (
  collection_id uuid NOT NULL REFERENCES collections ON DELETE CASCADE,
  id            text NOT NULL,
  -- 0 while the object is being uploaded.
  chunks        integer NOT NULL DEFAULT 0,
  created_at    timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (collection_id, id)
);

CREATE TABLE media_chunks (
  collection_id uuid NOT NULL,
  object_id     text NOT NULL,
  idx           integer NOT NULL CHECK (idx >= 0),
  bytes         integer NOT NULL,
  PRIMARY KEY (collection_id, object_id, idx),
  FOREIGN KEY (collection_id, object_id) REFERENCES media_objects ON DELETE CASCADE
);

