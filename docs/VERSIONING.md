# Versioning and releases

Each component Memuki ships has its own version and release. Components never check each other's version; they agree through the protocol and format versions below.

## Components

| Component | Directory | Tag | Release workflow | Published as |
|---|---|---|---|---|
| Client | `apps/client` | `client-v1.2.3` | [`release-client.yml`](../.github/workflows/release-client.yml) | Linux x64 build attached to the GitHub release |
| Sync server | `services/sync-server` | `sync-v1.2.3` | [`release-sync.yml`](../.github/workflows/release-sync.yml) | Image `ghcr.io/rowan-vr/memuki-sync:1.2.3` |

A new component, such as the catalog service planned for sharing, gets its own tag prefix (`catalog-v`), an entry in [`release-please-config.json`](../release-please-config.json), and a `release-<name>.yml` workflow.

Versions follow [Semantic Versioning](https://semver.org/):

| Bump | Client | Sync server |
|---|---|---|
| Major | Drops a sync protocol version, or a backup or import format it could open before | Drops a sync protocol version, or an upgrade needs manual steps from self-hosters (a changed setting, a manual migration) |
| Minor | New functionality | New functionality, or a new sync protocol version |
| Patch | Fixes | Fixes |

Before 1.0, versions are `0.MINOR.PATCH`, and a minor release may also contain breaking changes.

Pre-releases add `-alpha.N`, `-beta.N`, or `-rc.N`, and are marked as pre-releases on GitHub.

The client's build number, which app stores require to go up with each release, is the number of `client-v` tags. `release-client.yml` passes it to the build, so `pubspec.yaml` holds only the version.

## Channels

Each component is released on three channels:

| Channel | Released from | Versions | Server image tag |
|---|---|---|---|
| Alpha | `main` | `0.2.0-alpha.1`, `0.2.0-alpha.2`, … | `alpha` |
| Beta | `release/<component>-X.Y` | `0.1.0-beta.1`, …, `0.1.0-rc.1`, … | `beta` |
| Stable | `release/<component>-X.Y` | `0.1.0`, `0.1.1`, … | `latest` |

Every server image is also tagged with its version. A channel tag moves only to the highest version in that channel, so a patch to an older stable release does not take `latest` from a newer one. Self-hosters choose a channel or a version with `MEMUKI_VERSION` (see [Self-hosting](SELF_HOSTING.md#updates)).

On `main`, `release-please-config.json` sets `"versioning": "prerelease"` and `"prerelease": true`, so each release only increases the alpha number, whatever its commits. Both are needed: without `prerelease`, release-please drops the suffix and releases `0.1.0`. A release branch has its own config for its one component: betas and release candidates increase their number, and stable releases bump from commits as usual.

### Promoting

The **Release promote** workflow, run from the Actions tab with a component and a stage, moves a component to the next channel:

| Stage | What it does |
|---|---|
| `beta` | Creates `release/<component>-X.Y` from the component's latest `X.Y.0-alpha.N` tag and releases that code as `X.Y.0-beta.1`. Opens a pull request on `main` so its next alpha is `X.(Y+1).0-alpha.1`, and creates the label `backport release/<component>-X.Y`. |
| `rc` | Releases the head of the component's newest release branch as `X.Y.0-rc.1`. |
| `stable` | Releases it as `X.Y.0`. |

The promoted version is released right away, with its builds, image, and SBOMs. The workflow then opens a pull request on the release branch that sets its manifest and config, so release-please continues from that version (`beta.2`, `rc.2`, `X.Y.1`). Merge it before anything else on that branch.

The pull request on `main` sets `release-as` for the component. Once that version is released, `release.yml` opens a pull request that removes the setting again; until it is merged, release-please keeps proposing the same version.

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

## Releasing

Releases are prepared by [release-please](https://github.com/googleapis/release-please) in [`release.yml`](../.github/workflows/release.yml), from the [Conventional Commits](../CONTRIBUTING.md#commit-messages) on `main` and on each release branch:

1. On every push to a branch, it updates that branch's release pull request covering every component with changes since its last release. Each component's version is bumped from its commits (`feat` → minor, `fix` → patch, `!` → major; before 1.0, `!` → minor), its `CHANGELOG.md` gets the release notes, and the client's `pubspec.yaml` gets the new version.
2. A commit belongs to a component when it changes files in its directory. A commit that changes both appears in both release notes. Protocol changes always do, since the generated code is committed in both.
3. Merging the release pull request tags each component, creates its GitHub release with the same notes, and runs its release workflow. The SBOMs and third-party notices from [`compliance-full.yml`](../.github/workflows/compliance-full.yml) are attached to each new release.

A component is released only when it has a `feat`, `fix`, `perf`, or `revert` commit since its last release; other types do not appear in release notes.

Pull requests made with the workflow's own `GITHUB_TOKEN` start no workflows, so the workflows that open them (release, promote, backport) start Client, Server, Compliance, and CodeQL on their branches themselves, with [`run-checks.sh`](../.github/scripts/run-checks.sh). These runs show on the pull request's latest commit.

To rerun a release workflow for an existing tag, run `release-client.yml` or `release-sync.yml` from the Actions tab with the tag.
