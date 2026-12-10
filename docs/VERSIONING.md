# Versioning and releases

Each component Memuki ships has its own version and release. Components never check each other's version; they agree through the protocol and format versions below.

## Components

| Component | Directory | Tag | Release workflow | Published as |
|---|---|---|---|---|
| Client | `apps/client` | `client-v1.2.3` | [`release-client.yml`](../.github/workflows/release-client.yml) | Linux x64 build attached to the GitHub release; Android and iOS builds uploaded to Play and TestFlight |
| Sync server | `services/sync-server` | `sync-v1.2.3` | [`release-sync.yml`](../.github/workflows/release-sync.yml) | Image `ghcr.io/rowan-vr/memuki-sync:1.2.3` |

A new component, such as the catalog service planned for sharing, gets its own tag prefix (`catalog-v`), an entry in [`versions.sh`](../.github/scripts/versions.sh), and a `release-<name>.yml` workflow.

Versions follow [Semantic Versioning](https://semver.org/):

| Bump | Client | Sync server |
|---|---|---|
| Major | Drops a sync protocol version, or a backup or import format it could open before | Drops a sync protocol version, or an upgrade needs manual steps from self-hosters (a changed setting, a manual migration) |
| Minor | New functionality | New functionality, or a new sync protocol version |
| Patch | Fixes | Fixes |

Before 1.0, versions are `0.MINOR.PATCH`, and a minor release may also contain breaking changes.

Pre-releases add `-dev.N`, `-beta.N`, or `-rc.N`, and are marked as pre-releases on GitHub.

Versions come from git tags and branches only; no file in the repository holds one. `release-client.yml` passes the version from the tag to the build, and the build number is the number of minutes since 2020-01-01 UTC at build time. App stores require a build number that goes up with every upload and is never reused, across every branch; a commit count would repeat between `main` and a release branch. iOS takes only `X.Y.Z` as the version, so its builds drop the pre-release suffix, and the build number tells them apart. Every build also gets `--dart-define=MEMUKI_CHANNEL=<channel>`.

## Channels

Each component is released on four channels:

| Channel | Released from | Versions | Server image tag | Deployed to |
|---|---|---|---|---|
| Dev | every push to `main` | `0.2.0-dev.1`, `0.2.0-dev.4`, … | `dev` | development |
| Beta | `release/<component>-X.Y` | `0.1.0-beta.1`, `0.1.0-beta.2`, … | `beta` | staging |
| RC | `release/<component>-X.Y` | `0.1.0-rc.1`, `0.1.0-rc.2`, … | `rc` | staging |
| Release | `release/<component>-X.Y` | `0.1.0`, `0.1.1`, … | `latest` | production |

The number of a dev release is the number of commits on `main` since the newest release branch was cut, so it restarts with each new version and skips the commits that did not change the component. Before the first release branch, it counts from the first commit. Only the newest 10 dev releases of each component are kept on GitHub; their images stay in the registry.

Every server image is also tagged with its version. A channel tag moves only to the highest version in that channel, so a patch to an older release does not take `latest` from a newer one. Self-hosters choose a channel or a version with `MEMUKI_VERSION` (see [Self-hosting](SELF_HOSTING.md#updates)). The environments are described in [Deploying from GitHub](SELF_HOSTING.md#deploying-from-github).

Because `-dev` sorts after `-beta` and `-rc` in Semantic Versioning, `0.2.0-dev.5` counts as higher than `0.2.0-rc.1`. Versions are only compared within a channel, so this does not matter.

### Promoting

The **Release promote** workflow, run from the Actions tab with a component and a stage, moves a component to the next channel:

| Stage | What it does |
|---|---|
| `beta` | Creates `release/<component>-X.Y` from `main` and releases it as `X.Y.0-beta.1`. X.Y is the version `main`'s dev releases were building towards, or the version given in the workflow's `version` field, such as `1.0.0` for a major release. `main`'s dev releases continue with `X.(Y+1).0`. Creates the label `backport release/<component>-X.Y`. |
| `rc` | Releases the head of the component's newest release branch as `X.Y.0-rc.1`. |
| `release` | Releases it as `X.Y.0`. When the branch is already released, releases the fixes merged since as the next patch, `X.Y.1`. |

Each promoted version is released and deployed right away, with its builds, image, and SBOMs.

After that, each push to the release branch that changes the component releases the next number of its current stage: `beta.2`, `rc.2`. After a release, pushes release nothing until the next promotion to `release`.

### Mobile stores

Android and iOS builds use one app identity, `net.memuki.memuki`, so installing one channel replaces another. Builds of main (dev, beta, rc and release) share their data. Preview builds come from branches, so they keep theirs in a folder of their own (`lib/core/channel.dart`), and migrations that may never ship never touch the shared database.

| Channel | Play | TestFlight |
|---|---|---|
| Dev | internal testing track | internal group Dev |
| Beta, RC | closed testing track (`alpha`) | internal group Dev and external group Beta |
| Release | production track, as a draft to promote by hand | uploaded only, to submit for review by hand |
| Preview | none: each Client CI run attaches a debug APK | internal group Preview |

Flutter builds the app, and [fastlane](../apps/client/fastlane/Fastfile) signs and uploads it. iOS uses Xcode's cloud-managed signing with the App Store Connect API key, so no certificate or profile is stored. fastlane gives each build to its groups, so automatic distribution stays off on every group.

The **Preview build** workflow ([`preview.yml`](../.github/workflows/preview.yml)), run from the Actions tab on a branch, puts that branch on TestFlight to try iOS changes before they merge.

The secrets are kept in two GitHub environments:

| Environment | Deployment branches | Secrets |
|---|---|---|
| `app-stores-production` | `main`, `release/**` | `ANDROID_UPLOAD_KEYSTORE` (base64), `ANDROID_UPLOAD_KEYSTORE_PASSWORD`, `ANDROID_UPLOAD_KEY_ALIAS`, `ANDROID_UPLOAD_KEY_PASSWORD`, `PLAY_SERVICE_ACCOUNT_JSON`, `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY` (the `.p8` contents), `APPLE_TEAM_ID` |
| `app-stores-preview` | any branch, with a maintainer as required reviewer | `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY`, `APPLE_TEAM_ID` |

Play App Signing holds the app signing key; the keystore is the upload key. Play accepts API uploads only after the first app bundle has been uploaded in Play Console by hand.

### Fixes on a release branch

Fixes are merged to `main` first. Adding the label `backport release/<component>-X.Y` to the pull request, before or after merging, makes the [backport workflow](../.github/workflows/backport.yml) open the same change as a pull request on that branch. When the change does not apply cleanly, it says so on the original pull request, and the backport is done by hand.

## Protocol and format versions

Compatibility between components, and with data written by older versions, is decided by these integer versions only:

| Version | Defined in | Increases when |
|---|---|---|
| Sync protocol | `ProtocolVersions` in `services/sync-server/internal/server/server.go`; package `memuki.sync.v1` in `contracts/sync` | Messages or endpoints change in a way an older client or server cannot handle |
| Database schema | `schemaVersion` in `apps/client/lib/storage/database.dart` | The client's tables change (see [Changing the database schema](DEVELOPMENT.md#changing-the-database-schema)) |
| Backup format | `backupVersion` in `apps/client/lib/services/backup_service.dart` | The layout of `.membackup` files changes |

Later protocols and formats (the catalog API, dictionary packages, plugin manifests) get their own integer version too.

The server lists the sync protocol versions it accepts at `GET /v1/info`, and the client uses the highest version both support. The server keeps accepting a protocol version until its next major release, so a client is never cut off by a minor or patch server update.

The client states its protocol version in a `Memuki-Protocol` header on every `/v1/` request (`SyncApi.protocolVersion`). The server answers `426 Upgrade Required` with its `ServerInfo` when the header is missing or names a version it doesn't accept; `GET /v1/info` and the account pages under `/account` are exempt. The app then stops retrying quickly and its sync status says whether the app or the server needs updating.

Adding fields or endpoints keeps the protocol version. Server CI runs `buf breaking` on `contracts/sync` against `main`, so a change that breaks the wire format of `memuki.sync.v1` fails the pull request; such a change goes in a new protocol version instead.

## Compatibility

A new client keeps working with older servers: it reads the server's protocol versions from `GET /v1/info` and uses only what that server supports. Self-hosted servers are often older than the clients that connect to them.

## Releasing

[`release.yml`](../.github/workflows/release.yml) runs on every push to `main` and to a release branch, and releases each component whose directory changed since its last release on that branch. [`versions.sh`](../.github/scripts/versions.sh) works out the version and the previous tag, and [`create-release.sh`](../.github/scripts/create-release.sh) tags the commit and creates the GitHub release. The release then runs the component's release workflow and, for the sync server, [`deploy-sync.yml`](../.github/workflows/deploy-sync.yml).

The release notes list the `feat`, `fix`, `perf`, and `revert` [Conventional Commits](../CONTRIBUTING.md#commit-messages) that changed the component's directory since the previous release. A commit that changes both components appears in both release notes. Protocol changes always do, since the generated code is committed in both.

The SBOMs and third-party notices from [`compliance-full.yml`](../.github/workflows/compliance-full.yml) are attached to every beta, release candidate, and release. Dev releases do not get them, because the full scan takes long.

Releases and pull requests made with the workflow's own `GITHUB_TOKEN` start no workflows. So the release workflows call the build and deploy workflows themselves, and the backport workflow starts Client, Server, Compliance, and CodeQL on the branches it opens with [`run-checks.sh`](../.github/scripts/run-checks.sh).

To rerun a release workflow for an existing tag, run `release-client.yml` or `release-sync.yml` from the Actions tab with the tag. `bash .github/scripts/versions_test.sh` checks `versions.sh` against a throwaway repository.
