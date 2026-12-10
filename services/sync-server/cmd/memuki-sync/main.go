// Command memuki-sync runs the Memuki sync server.
package main

import (
	"cmp"
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net/http"
	"net/url"
	"os"
	"os/signal"
	"strconv"
	"syscall"
	"time"

	"github.com/go-webauthn/webauthn/webauthn"

	"github.com/rowan-vr/memuki/services/sync-server/internal/accounts"
	"github.com/rowan-vr/memuki/services/sync-server/internal/auth"
	"github.com/rowan-vr/memuki/services/sync-server/internal/batches"
	"github.com/rowan-vr/memuki/services/sync-server/internal/db"
	"github.com/rowan-vr/memuki/services/sync-server/internal/oidc"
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

	providers, err := oidc.Load(ctx, os.Getenv("MEMUKI_PROVIDERS_FILE"), os.Getenv("MEMUKI_PUBLIC_URL"))
	if err != nil {
		return fmt.Errorf("sign-in providers: %w", err)
	}
	for _, p := range providers {
		slog.Info("sign-in provider", "id", p.ID)
	}

	opts := server.Options{DevSignIn: os.Getenv("MEMUKI_DEV_SIGNIN") == "1", Providers: providers,
		MediaDir: cmp.Or(os.Getenv("MEMUKI_MEDIA_DIR"), "data/media")}
	opts.AppAssociation = os.Getenv("MEMUKI_APP_ASSOCIATION") != "off"
	if opts.Passkeys, err = passkeys(os.Getenv("MEMUKI_PUBLIC_URL"), os.Getenv("MEMUKI_PASSKEY_RP_ID"), opts.AppAssociation); err != nil {
		return fmt.Errorf("passkeys: %w", err)
	}
	if q := os.Getenv("MEMUKI_STORAGE_QUOTA_MB"); q != "" {
		if opts.StorageQuotaMB, err = strconv.ParseInt(q, 10, 64); err != nil || opts.StorageQuotaMB < 0 {
			return fmt.Errorf("MEMUKI_STORAGE_QUOTA_MB must be a number of MiB, 0 for no limit: %q", q)
		}
	}
	if err := batches.NewStore(pool, 0, opts.MediaDir).SweepMedia(ctx); err != nil {
		return fmt.Errorf("media directory: %w", err)
	}
	if opts.DevSignIn {
		slog.Warn("MEMUKI_DEV_SIGNIN is set: anyone can create accounts without signing in")
	}

	srv := &http.Server{Addr: addr, Handler: server.New(pool, keys, opts), ReadHeaderTimeout: 10 * time.Second}
	served := make(chan error, 1)
	go func() { served <- srv.ListenAndServe() }()
	slog.Info("listening", "addr", addr, "version", server.Version)

	select {
	case err := <-served:
		return err
	case <-ctx.Done():
	}
	shutdown, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	return srv.Shutdown(shutdown)
}

// passkeys configures WebAuthn for the account page at publicURL. Passkeys are
// bound to rpID (default: publicURL's host), which must be that host or a
// parent domain of it, and must never change. No public URL turns passkeys off.
// With app, the official app's ceremonies are accepted too.
func passkeys(publicURL, rpID string, app bool) (*webauthn.WebAuthn, error) {
	if publicURL == "" {
		return nil, nil
	}
	u, err := url.Parse(publicURL)
	if err != nil || u.Host == "" {
		return nil, fmt.Errorf("MEMUKI_PUBLIC_URL %q is not a URL", publicURL)
	}
	if rpID == "" {
		rpID = u.Hostname()
	}
	slog.Info("passkeys", "rp_id", rpID, "app", app)
	origins := []string{u.Scheme + "://" + u.Host}
	if app {
		origins = append(origins, server.AppOrigins(rpID)...)
	}
	return webauthn.New(&webauthn.Config{RPID: rpID, RPDisplayName: "Memuki", RPOrigins: origins})
}
