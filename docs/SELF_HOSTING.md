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
  "google":    { "client_id": "…", "client_secret": "…",
                 "desktop_client_id": "…", "desktop_client_secret": "…",
                 "ios_client_id": "…", "android_client_id": "…" },
  "microsoft": { "client_id": "…", "client_secret": "…",
                 "desktop_client_id": "…" },
  "apple":     { "client_id": "…", "team_id": "…", "key_id": "…",
                 "key_file": "/etc/memuki/apple.p8", "bundle_id": "…" },
  "oidc": [
    { "name": "Authentik", "issuer": "https://auth.example.org",
      "client_id": "…", "client_secret": "…", "desktop_client_id": "…" }
  ]
}
```

Register Memuki with each provider as a web application whose redirect URI is `https://<your domain>/account/oidc/callback`:

- **Google:** an OAuth client of type *Web application* in the Google Cloud console.
- **Microsoft:** an app registration in Microsoft Entra for *personal Microsoft accounts and accounts in any organizational directory*, with a client secret.
- **Apple:** a Services ID (its identifier is the `client_id`) with *Sign in with Apple* enabled, and a key for Sign in with Apple. Put the downloaded `.p8` key in `config/` and set `team_id` and `key_id`. Apple accepts only HTTPS redirect URIs on a real domain.
- **Generic OIDC** (Authentik, Keycloak, and others): any provider that publishes `/.well-known/openid-configuration` at its issuer URL. You can add several, each with its own name.

The desktop app signs in with Google, Microsoft, and generic OIDC providers itself, through a second client: add `desktop_client_id` (and `desktop_client_secret` for Google) to the provider. The server sends these to the app, so they must not be confidential. Register them as public clients that allow PKCE and the loopback redirect URI `http://127.0.0.1/callback` on any port:

- **Google:** an OAuth client of type *Desktop app*. Google gives it a secret, which is not confidential for this type.
- **Microsoft:** in the same app registration, the platform *Mobile and desktop applications* with redirect URI `http://127.0.0.1/callback`, and *Allow public client flows* turned on. The portal does not accept an `http://127.0.0.1` URI, so add it in the app registration's *Manifest*, under `publicClient.redirectUris`. Microsoft ignores the port but matches the host and path, so `http://localhost` does not work. Set `desktop_client_id` to the same client ID.
- **Generic OIDC:** a public client with PKCE whose redirect URIs allow `http://127.0.0.1/callback` on any port.

A provider without `desktop_client_id`, and Apple always, signs the desktop app in through the server's own page in the browser instead, which passes the result back to the app.

The mobile apps reuse these clients where they can:

- **Google:** `ios_client_id` is an OAuth client of type *iOS* for the app's bundle ID. `android_client_id` is an OAuth client of type *Android* in the same Google Cloud project, for the package name `net.memuki.memuki` and the SHA-1 of each signing certificate (Play app signing, upload, debug). Google's Android sign-in issues tokens for the web `client_id`, which the server accepts from apps too; setting `android_client_id` only tells the app to use it. Without these, the mobile apps sign in to Google through the server's page.
- **Microsoft:** add the redirect URI `net.memuki.memuki://callback` to the same *Mobile and desktop applications* platform; `desktop_client_id` stays the same.
- **Apple:** `bundle_id` is the app's bundle ID, for Sign in with Apple in the iOS and macOS app.
- **Generic OIDC:** the same public client, with the redirect URI `net.memuki.memuki://callback` added.

Passkeys need no setup: the account page offers them on every server. They are bound to `DOMAIN`, or to a parent domain of it if you set `PASSKEY_RP_ID` in `.env` (for example `example.org` for `sync.example.org`). Decide this before anyone registers a passkey: changing it later makes every existing passkey stop working.

The Android app uses these passkeys through the system's own passkey sheet. (The iOS app can only do that for domains listed in the app itself, so on a self-hosted server it uses the server's page in the browser.) For that, the server serves `/.well-known/apple-app-site-association` and `/.well-known/assetlinks.json`, which tell iOS and Android that the official Memuki app may use passkeys for your domain. They give the app no access to anything else, and your server none to anyone's passkeys. Turn this off with `APP_ASSOCIATION=off` in `.env`; the app then uses passkeys through the server's page in the browser. With `PASSKEY_RP_ID` set to a parent domain, the files must also be served there, for example with a Caddy site for that domain that sends `/.well-known/*` to the sync server:

```caddy
example.org {
	handle /.well-known/* {
		reverse_proxy server:8080
	}
	respond 404
}
```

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

To update by hand instead, run `sudo docker compose pull && sudo docker compose up -d`. `MEMUKI_VERSION` in `.env` chooses what to follow: `latest` (the default) for releases, `rc`, `beta`, or `dev` for pre-releases, or a version such as `0.1.0` (the release tagged `sync-v0.1.0`) to stay on one release. Minor and patch releases keep accepting every sync protocol version the previous one did.

Database migrations run when the server starts and only go forward, so going back to an older release after a migration needs the database from a backup.

To build the image from source instead: `docker build -t ghcr.io/rowan-vr/memuki-sync:latest services/sync-server` in a checkout of this repository.

## Deploying from GitHub

The memuki.app servers are deployed from GitHub Actions instead of by the update timer: [`deploy-sync.yml`](../.github/workflows/deploy-sync.yml) connects over SSH and runs [`memuki-deploy`](../services/sync-server/deploy/memuki-deploy) on the machine. One machine runs three environments, each with its own database:

| Environment | Domain | Gets |
|---|---|---|
| production | `sync.<domain>` | every release, when it is promoted |
| staging | `sync.staging.<domain>` | every beta and release candidate |
| development | `sync.dev.<domain>` | every dev release, so every push to `main` |

Production is the stack in `/srv/memuki-sync`. Its Caddy also serves the other two, which run in `/srv/memuki-sync-staging` and `/srv/memuki-sync-development` and are created with an empty database and no sign-in providers on their first deploy. Each deploy also ships the service's privacy policy and terms from [`deploy/legal`](../services/sync-server/deploy/legal), and its support page, which production's Caddy serves at `memuki.net/privacy`, `memuki.net/terms`, and `memuki.net/support`. See [Channels](VERSIONING.md#channels) for which versions are released when.

To deploy another version, such as an older one to roll back, run **Deploy sync server** from the Actions tab with the environment and the version. Each deploy shows up under the repository's environments and deployments. Migrations only go forward, so rolling back past a migration fails; see [Updates](#updates).

### Setting up the machine

1. Install production as described in [Install](#install), without the update timer, and add this line to `/srv/memuki-sync/.env`:

   ```sh
   COMPOSE_FILE=compose.yaml:compose.edge.yaml
   ```

2. Point the A (and AAAA) records of `sync.staging.<domain>` and `sync.dev.<domain>` at the machine.

3. Create the deploy user, which may run Docker, and give it the environments' directories. Docker access is equal to root access; the SSH key below can only run `memuki-deploy`.

   ```sh
   sudo useradd --system --create-home --shell /bin/sh --groups docker deploy
   sudo chown -R deploy: /srv/memuki-sync
   sudo install -d -o deploy -g deploy /srv/memuki-sync-staging /srv/memuki-sync-development
   sudo curl -fsSL -o /usr/local/bin/memuki-deploy \
     https://raw.githubusercontent.com/rowan-vr/memuki/main/services/sync-server/deploy/memuki-deploy
   sudo chmod 755 /usr/local/bin/memuki-deploy
   ```

   Install `memuki-deploy` again the same way when it changes.

4. Create a key pair on your own computer, and allow its public key to run only `memuki-deploy`:

   ```sh
   ssh-keygen -t ed25519 -N '' -C github-deploy -f memuki-deploy-key
   ```

   On the machine, put this line in `/home/deploy/.ssh/authorized_keys` (directory mode 700, file mode 600, both owned by `deploy`), with the contents of `memuki-deploy-key.pub` at the end:

   ```
   command="/usr/local/bin/memuki-deploy",restrict ssh-ed25519 AAAA... github-deploy
   ```

5. Give the repository the private key and the machine's address, then delete the private key from your computer:

   ```sh
   gh secret set DEPLOY_SSH_KEY < memuki-deploy-key
   gh variable set DEPLOY_HOST --body deploy@<machine>
   ssh-keyscan <machine> | gh variable set DEPLOY_SSH_KNOWN_HOSTS
   rm memuki-deploy-key
   ```

6. Deploy production once by hand (Actions → **Deploy sync server** → production, with the newest release). Staging and development are created by their first deploys.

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

Server backups are part of Phase 7 ([#113](https://github.com/rowan-vr/memuki/issues/113)). Until then, the data lives in two Docker volumes: `postgres` (the database) and `media` (synced images, audio, and video, encrypted by the clients). Back up both together; outside Docker, `MEMUKI_MEDIA_DIR` sets the media directory (default `data/media`).
