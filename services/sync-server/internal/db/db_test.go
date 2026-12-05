package db

import (
	"context"
	"os"
	"testing"
)

// testURL returns the test database, or skips when none is configured
// (CI sets TEST_DATABASE_URL; locally, see compose.yaml).
func testURL(t *testing.T) string {
	t.Helper()
	url := os.Getenv("TEST_DATABASE_URL")
	if url == "" {
		t.Skip("TEST_DATABASE_URL is not set")
	}
	return url
}

func TestOpenAppliesMigrationsAndIsRepeatable(t *testing.T) {
	ctx := context.Background()
	url := testURL(t)
	files, err := migrations.ReadDir("migrations")
	if err != nil {
		t.Fatal(err)
	}
	for range 2 {
		pool, err := Open(ctx, url)
		if err != nil {
			t.Fatal(err)
		}
		var applied int
		err = pool.QueryRow(ctx, "SELECT count(*) FROM goose_db_version WHERE version_id > 0 AND is_applied").Scan(&applied)
		pool.Close()
		if err != nil {
			t.Fatal(err)
		}
		if applied != len(files) {
			t.Errorf("applied migrations = %d, want %d", applied, len(files))
		}
	}
}

func TestOpenRejectsBadURL(t *testing.T) {
	if _, err := Open(context.Background(), "not a url"); err == nil {
		t.Error("want an error for a malformed URL")
	}
}

func TestOpenFailsWhenUnreachable(t *testing.T) {
	if _, err := Open(context.Background(), "postgres://memuki@127.0.0.1:1/memuki?connect_timeout=1"); err == nil {
		t.Error("want an error for an unreachable database")
	}
}
