# Self-hosting the sync server

The sync server relays encrypted changes between a user's devices. It runs as three containers: the server, PostgreSQL, and [Caddy](https://caddyserver.com/), which gets and renews HTTPS certificates on its own. The files are in [`services/sync-server/deploy`](../services/sync-server/deploy).

## Requirements

- A Linux machine with Docker and the Docker Compose plugin. One vCPU and 1 GB of memory are enough to start; media storage grows with use.
- A domain name whose A (and AAAA, for IPv6) record points at the machine.
- Ports 80 and 443 open to the internet. Caddy needs port 80 for the certificate challenge and to redirect to HTTPS.

## Install

The server runs from released images (`ghcr.io/rowan-vr/memuki-sync`), so the machine needs only the files in `deploy/`:

```sh
sudo mkdir -p /srv/memuki-sync && cd /srv/memuki-sync
base=https://raw.githubusercontent.com/rowan-vr/memuki/main/services/sync-server/deploy
for f in compose.yaml Caddyfile .env.example memuki-sync-update.service memuki-sync-update.timer; do
  sudo curl -fsSLO "$base/$f"
done
sudo cp .env.example .env && sudo chmod 600 .env && sudo mkdir -p config
```

Edit `.env`: set `DOMAIN` to your domain and `POSTGRES_PASSWORD` to the output of `openssl rand -hex 32`. Then start it:

```sh
sudo docker compose up -d
```

Check that it answers over HTTPS. The first start takes a moment while Caddy gets the certificate; `sudo docker compose logs caddy` shows why when it fails, usually DNS that has not updated yet or a closed port 80.

```sh
curl https://<your domain>/healthz   # ok
```

The account page is at `https://<your domain>/account`.

## Sign-in providers

People sign in with the providers you configure in `config/providers.json` next to `compose.yaml`. Leave out the ones you don't use; a provider's button appears on the account page when it is configured. The server reads the file when it starts, so restart it after a change (`sudo docker compose restart server`).

```json
{
  "google":    { "client_id": "…", "client_secret": "…" },
  "microsoft": { "client_id": "…", "client_secret": "…" },
  "apple":     { "client_id": "…", "team_id": "…", "key_id": "…",
                 "key_file": "/etc/memuki/apple.p8" },
  "oidc": [
    { "name": "Authentik", "issuer": "https://auth.example.org",
      "client_id": "…", "client_secret": "…" }
  ]
}
```

Register Memuki with each provider as a web application whose redirect URI is `https://<your domain>/account/oidc/callback`:

- **Google:** an OAuth client of type *Web application* in the Google Cloud console.
- **Microsoft:** an app registration in Microsoft Entra for *personal Microsoft accounts and accounts in any organizational directory*, with a client secret.
- **Apple:** a Services ID (its identifier is the `client_id`) with *Sign in with Apple* enabled, and a key for Sign in with Apple. Put the downloaded `.p8` key in `config/` and set `team_id` and `key_id`. Apple accepts only HTTPS redirect URIs on a real domain.
- **Generic OIDC** (Authentik, Keycloak, and others): any provider that publishes `/.well-known/openid-configuration` at its issuer URL. You can add several, each with its own name.

Passkeys need no setup: the account page offers them on every server. They are bound to `DOMAIN`, or to a parent domain of it if you set `PASSKEY_RP_ID` in `.env` (for example `example.org` for `sync.example.org`). Decide this before anyone registers a passkey: changing it later makes every existing passkey stop working.

Memuki asks providers only for the `openid` scope and stores only the issuer and the user's subject ID; no email or name.

The server runs as user 65532, so make the files readable by it and no one else:

```sh
sudo chown -R 65532 config && sudo chmod 600 config/*
```

## Updates

Every sync server release publishes a new image (see [Versioning and releases](VERSIONING.md)). To install releases automatically, enable the update timer, which checks every 15 minutes and restarts the server only when the image changed:

```sh
sudo cp memuki-sync-update.service memuki-sync-update.timer /etc/systemd/system/
sudo systemctl daemon-reload && sudo systemctl enable --now memuki-sync-update.timer
```

To update by hand instead, run `sudo docker compose pull && sudo docker compose up -d`. `MEMUKI_VERSION` in `.env` chooses what to follow: `latest` (the default) for stable releases, `beta` or `alpha` for pre-releases, or a version such as `0.1.0` (the release tagged `sync-v0.1.0`) to stay on one release. Minor and patch releases keep accepting every sync protocol version the previous one did.

Database migrations run when the server starts and only go forward, so going back to an older release after a migration needs the database from a backup.

To build the image from source instead: `docker build -t ghcr.io/rowan-vr/memuki-sync:latest services/sync-server` in a checkout of this repository.

## Firewall

Allow only SSH, HTTP, and HTTPS, for example with `ufw`:

```sh
ufw allow OpenSSH && ufw allow 80/tcp && ufw allow 443 && ufw enable
```

Docker publishes ports past `ufw`'s rules, so the compose file publishes only Caddy's ports; PostgreSQL and the server are reachable only inside the compose network.

## Storage limits

`STORAGE_QUOTA_MB` in `.env` limits how much each account may sync, in MiB; `0` (the default) means no limit. An account over its limit can still pull, but its pushes are refused until it is under the limit again. To give one account its own limit, set `storage_quota_mb` on its row (`0` for no limit, `NULL` to use the server's again), with the account ID from its account page:

```sh
sudo docker compose exec postgres psql -U memuki -c \
  "UPDATE accounts SET storage_quota_mb = 10240 WHERE id = '<account ID>'"
```

## Never in production

`MEMUKI_DEV_SIGNIN=1` lets anyone create an account without signing in. It is for development and tests only, and the production compose file does not set it.

## Backups

Server backups are part of Phase 7 ([#113](https://github.com/rowan-vr/memuki/issues/113)). Until then, the data lives in the `postgres` Docker volume.
