# Versioning and releases

Each component Memuki ships has its own version and release. Components never check each other's version; they agree through the protocol and format versions below.

## Components

| Component | Directory | Tag | Release workflow | Published as |
|---|---|---|---|---|
| Client | `apps/client` | `client-v1.2.3` | [`release-client.yml`](../.github/workflows/release-client.yml) | Linux builds (x64, arm64) attached to the GitHub release |
| Sync server | `services/sync-server` | `sync-v1.2.3` | [`release-sync.yml`](../.github/workflows/release-sync.yml) | Image `ghcr.io/rowan-vr/memuki-sync:1.2.3` |

A new component, such as the catalog service planned for sharing, gets its own tag prefix (`catalog-v`), an entry in [`release-please-config.json`](../release-please-config.json), and a `release-<name>.yml` workflow.

Versions follow [Semantic Versioning](https://semver.org/):

| Bump | Client | Sync server |
|---|---|---|
| Major | Drops a sync protocol version, or a backup or import format it could open before | Drops a sync protocol version, or an upgrade needs manual steps from self-hosters (a changed setting, a manual migration) |
| Minor | New functionality | New functionality, or a new sync protocol version |
| Patch | Fixes | Fixes |

Before 1.0, versions are `0.MINOR.PATCH`, and a minor release may also contain breaking changes.

Pre-releases add `-alpha.N`, `-beta.N`, or `-rc.N`. They are marked as pre-releases on GitHub, and server pre-releases are published only under their version, never as `latest`.

Memuki is in alpha: `release-please-config.json` sets `"versioning": "prerelease"`, so every release only increases the pre-release number (`0.1.0-alpha.1`, `0.1.0-alpha.2`, …), whatever its commits. To move on, merge a commit that changes each component with a `Release-As:` footer:

- To beta: `Release-As: 0.1.0-beta.1`. Changing `prerelease-type` alone is not enough; it only names the suffix when a version has none.
- To a regular release: `Release-As: 0.1.0`, and remove `versioning` and `prerelease-type` from the config in the same pull request. Without the footer, the next release would skip to `0.2.0`.

The client's build number, which app stores require to go up with each release, is the number of `client-v` tags. `release-client.yml` passes it to the build, so `pubspec.yaml` holds only the version.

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

Releases are prepared by [release-please](https://github.com/googleapis/release-please) in [`release.yml`](../.github/workflows/release.yml), from the [Conventional Commits](../CONTRIBUTING.md#commit-messages) on `main`:

1. On every push to `main`, it updates one release pull request covering every component with changes since its last release. Each component's version is bumped from its commits (`feat` → minor, `fix` → patch, `!` → major; before 1.0, `!` → minor), its `CHANGELOG.md` gets the release notes, and the client's `pubspec.yaml` gets the new version.
2. A commit belongs to a component when it changes files in its directory. A commit that changes both appears in both release notes. Protocol changes always do, since the generated code is committed in both.
3. Merging the release pull request tags each component, creates its GitHub release with the same notes, and runs its release workflow. The SBOMs and third-party notices from [`compliance-full.yml`](../.github/workflows/compliance-full.yml) are attached to each new release.

Pull requests made with the workflow's own `GITHUB_TOKEN` start no workflows, so after updating the release pull request, `release.yml` runs Client, Server, Compliance, and CodeQL on its branch itself. These runs show on the release pull request's latest commit.

To choose a version instead, such as a pre-release, add a `Release-As: 1.2.0-rc.1` footer to a commit that changes the component.

To rerun a release workflow for an existing tag, run `release-client.yml` or `release-sync.yml` from the Actions tab with the tag.
