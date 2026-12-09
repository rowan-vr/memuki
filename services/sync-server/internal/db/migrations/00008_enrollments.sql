-- +goose Up
-- A device enrolling another: the data key sealed with a short code that the
-- unlocked device shows and the user types on the new one. One per account,
-- for EnrollmentAge; the server can't open it.
CREATE TABLE enrollments (
  account_id uuid PRIMARY KEY REFERENCES accounts ON DELETE CASCADE,
  sealed     bytea NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
