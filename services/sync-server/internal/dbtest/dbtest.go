// Package dbtest gives tests a migrated PostgreSQL database.
package dbtest

import (
	"context"
	"os"
	"testing"

	"github.com/jackc/pgx/v5/pgxpool"

	"github.com/rowan-vr/memuki/services/sync-server/internal/db"
)

// Pool opens the database in TEST_DATABASE_URL, or skips the test when it is
// not set (CI sets it; locally, see compose.yaml). Tests share the database,
// so each one works with rows it created.
func Pool(t *testing.T) *pgxpool.Pool {
	t.Helper()
	url := os.Getenv("TEST_DATABASE_URL")
	if url == "" {
		t.Skip("TEST_DATABASE_URL is not set")
	}
	pool, err := db.Open(context.Background(), url)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(pool.Close)
	return pool
}
