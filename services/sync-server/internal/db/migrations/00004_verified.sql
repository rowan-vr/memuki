-- +goose Up
-- When a browser last proved who it is (signing in or confirming). Changing
-- sign-in methods or deleting the account needs a recent one.
ALTER TABLE devices ADD COLUMN verified_at timestamptz NOT NULL DEFAULT now();
