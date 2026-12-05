// Command memuki-sync runs the Memuki sync server.
package main

import (
	"cmp"
	"context"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/rowan-vr/memuki/services/sync-server/internal/accounts"
	"github.com/rowan-vr/memuki/services/sync-server/internal/auth"
	"github.com/rowan-vr/memuki/services/sync-server/internal/db"
	"github.com/rowan-vr/memuki/services/sync-server/internal/server"
)

func main() {
	if err := run(); err != nil {
		slog.Error("sync server stopped", "err", err)
		os.Exit(1)
	}
}

func run() error {
	url := os.Getenv("DATABASE_URL")
	if url == "" {
		return errors.New("DATABASE_URL is not set")
	}
	addr := cmp.Or(os.Getenv("LISTEN_ADDR"), ":8080")

	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	pool, err := db.Open(ctx, url)
	if err != nil {
		return err
	}
	defer pool.Close()

	keys, err := auth.LoadKeys(ctx, pool)
	if err != nil {
		return err
	}
	go accounts.NewStore(pool).RunCleanup(ctx, time.Hour)

	opts := server.Options{DevSignIn: os.Getenv("MEMUKI_DEV_SIGNIN") == "1"}
	if opts.DevSignIn {
		slog.Warn("MEMUKI_DEV_SIGNIN is set: anyone can create accounts without signing in")
	}

	srv := &http.Server{Addr: addr, Handler: server.New(pool, keys, opts), ReadHeaderTimeout: 10 * time.Second}
	served := make(chan error, 1)
	go func() { served <- srv.ListenAndServe() }()
	slog.Info("listening", "addr", addr)

	select {
	case err := <-served:
		return err
	case <-ctx.Done():
	}
	shutdown, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	return srv.Shutdown(shutdown)
}
