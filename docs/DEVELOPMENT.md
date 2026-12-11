# Memuki — Development Guide

How to set up, run, test, and build Memuki. For contribution rules (CLA, pull requests, commit messages), see [CONTRIBUTING.md](../CONTRIBUTING.md).

All `flutter` and `dart` commands go through [FVM](https://fvm.app/) so everyone uses the Flutter version pinned in [`.fvmrc`](../.fvmrc). Unless stated otherwise, commands run from `apps/client/`.

## Prerequisites

### System packages

Linux is the current development target. Install Git, the tools FVM and Flutter need, and the Linux desktop build dependencies. GStreamer plays sounds, and its plugins decide which formats play (base: Ogg, Vorbis, Opus; good: MP3, FLAC, WAV; libav: AAC). libmpv plays videos. libsecret keeps the sync sign-in in the system keyring.

Arch Linux:

```sh
sudo pacman -S --needed git curl unzip xz zip clang cmake ninja pkgconf gtk3 \
  gstreamer gst-plugins-base gst-plugins-good gst-libav mpv libsecret
```

Debian / Ubuntu:

```sh
sudo apt-get install git curl unzip xz-utils zip clang cmake ninja-build pkg-config libgtk-3-dev \
  libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev gstreamer1.0-plugins-good gstreamer1.0-libav libmpv-dev libsecret-1-dev
```

Fedora:

```sh
sudo dnf install git curl unzip xz zip clang cmake ninja-build pkgconf-pkg-config gtk3-devel \
  gstreamer1-devel gstreamer1-plugins-base-devel gstreamer1-plugins-good mpv-devel
# AAC sound and mpv-devel come from RPM Fusion.
```

### FVM

Install FVM by following the [FVM installation guide](https://fvm.app/documentation/getting-started/installation), for example:

```sh
curl -fsSL https://fvm.app/install.sh | bash
```

A separate Flutter installation is not required; FVM downloads the pinned version.

## First run

```sh
git clone git@github.com:rowan-vr/memuki.git
cd memuki
fvm install                # Downloads the Flutter version from .fvmrc
cd apps/client
fvm flutter doctor         # Checks the toolchain; the Linux toolchain must be ✓
fvm flutter pub get        # Installs dependencies and generates localizations
fvm flutter run -d linux
```

A window titled "Memuki" opens with Home, Decks, and Settings in a sidebar (plus Developer in debug builds). Narrowing the window switches to a rail of icons, then to a bottom navigation bar.

## Daily workflow

### Running

```sh
fvm flutter run -d linux
```

While it runs, press `r` to hot reload (keeps app state), `R` to hot restart (resets state), and `q` to quit.

The app runs once per session: starting it again brings the running window to the front. Sign-in pages in the browser link back to the app through `memuki://`; to make that work for a development build, run `tool/register_url_scheme.sh` once in `apps/client` (it registers the debug bundle that `flutter run` builds).

### Before pushing

CI runs the same checks. Run them locally first:

```sh
fvm dart format . && fvm dart run build_runner build && fvm flutter analyze && fvm flutter test
```

Commit any files these commands change.

### Command reference

| Command | Purpose |
|---|---|
| `fvm flutter pub get` | Install dependencies; regenerate localizations |
| `fvm flutter run -d linux` | Run the app in debug mode |
| `fvm flutter test` | Run all tests |
| `fvm flutter analyze` | Static analysis and lints |
| `fvm dart format .` | Format all Dart code |
| `fvm dart run build_runner build` | Regenerate code (routes) |
| `fvm dart run build_runner watch` | Regenerate code on every change |
| `fvm flutter build linux` | Release build in `build/linux/x64/release/bundle/` |
| `fvm flutter pub outdated` | List dependency updates |

## Testing

### Running tests

```sh
fvm flutter test                                          # All tests
fvm flutter test test/presentation/app_shell_test.dart    # One file
fvm flutter test --plain-name 'compact window'            # Tests whose name contains the text
fvm flutter test --coverage                               # Writes coverage/lcov.info
```

To view coverage as HTML, install `lcov` (e.g. `sudo pacman -S lcov`) and run:

```sh
genhtml coverage/lcov.info -o coverage/html
xdg-open coverage/html/index.html
```

`coverage/` is ignored by Git.

### Writing tests

- Tests live in `test/` and mirror the `lib/` structure: tests for `lib/core/logging.dart` go in `test/core/logging_test.dart`.
- Plain Dart logic gets unit tests (`test()`). Widgets get widget tests (`testWidgets()`).
- `test/helpers/pump_app.dart` provides `tester.pumpApp(size: ...)`, which pumps the full app in a window of the given size.
- Replace dependencies with Riverpod overrides instead of global fakes:

  ```dart
  await tester.pumpWidget(
    ProviderScope(
      overrides: [someRepositoryProvider.overrideWithValue(FakeRepository())],
      child: const MemukiApp(),
    ),
  );
  ```

- Find widgets by type or by their English text; tests run with the English locale.

### Database tests

- `test/helpers/test_database.dart`: `openTestDatabase()` gives an in-memory database, and `Repositories(db).seedCollection()` a small collection for focused tests.
- `lib/dev/collection_generator.dart`: `GeneratedCollection.generate(seed: ...)` builds a whole collection (deck and tag trees, notes, cards, review history, scheduling state, media) from a seed. The same seed always gives the same entities. The developer tool uses it too.
- `test/helpers/fixtures.dart`: `openFixtureDatabase()` fixes the clock and HLC node, so a generated collection also gives the same rows and timestamps and a failure can be rerun from its seed. `dumpTables(db)` returns every row of every table for before/after comparisons.
- `test/storage/rollback_test.dart` makes every repository write fail at its last step and checks that the database is unchanged. **A new write method must be added to its `_writes` list**, or it is not checked.
- `test/storage/persistence_test.dart` writes a generated collection to a database file and media folder, reopens both, and checks that everything reads back the same.

## Developer tool

`tool/memuki.dart` inspects and edits data without the app, through the same repositories, so changes are timestamped and reach the outbox like the app's own. It works on the app's database (`~/.local/share/net.memuki.memuki/memuki.sqlite` on Linux) unless `--db` points elsewhere. Close the app while editing: it does not notice changes made by other programs.

```bash
cd apps/client
fvm dart run tool/memuki.dart help                   # All commands
fvm dart run tool/memuki.dart generate --seed 1      # A generated collection to play with
fvm dart run tool/memuki.dart info                   # Schema, clock, visible/deleted/hidden rows
fvm dart run tool/memuki.dart tree                   # Decks, tags, and note types
fvm dart run tool/memuki.dart show <id or name>      # Any entity, including hidden ones
```

| Group | Commands |
|---|---|
| Inspect | `info`, `collections`, `tree`, `notes`, `cards`, `show`, `outbox`, `check` |
| Generate | `generate` |
| Edit | `collection`, `deck`, `tag`, `notetype`, `note`, `card` (each with `add`, `rename`, `move`, `delete`, … as fitting), `review`, `media` |
| Raw | `sql "<query>"` (read-only), `reset --yes` (moves the database and media into a backup folder) |

Entities can be named by full ID, the start or end of their ID (lists show the last 8 characters), or their name. To run it from anywhere, add a function to `~/.bashrc` (with the path to your checkout):

```bash
memuki() { (cd ~/Programming/memuki/apps/client && fvm dart run tool/memuki.dart "$@"); }
```

The storage code has no Flutter imports so that it runs here; only `lib/storage/open_database.dart` and `lib/storage/providers.dart` use Flutter.

## Code generation

Some Dart code is generated from other files:

| Source | Generated | Regenerated by |
|---|---|---|
| Route classes in `lib/presentation/routing/router.dart` | `router.g.dart` | `fvm dart run build_runner build` |
| Strings in `lib/l10n/app_en.arb` | `lib/l10n/generated/` | `fvm flutter pub get`, `fvm flutter run`, `fvm flutter build` |
| Database tables in `lib/storage/` | `database.g.dart` | `fvm dart run build_runner build` |
| Database schema versions | `drift_schemas/`, `test/storage/generated_migrations/` | `fvm dart run drift_dev make-migrations` |

Generated files are committed, so a fresh checkout builds without running generators first. CI regenerates them and fails if the result differs from what is committed. When that check fails, run `fvm dart run build_runner build` and `fvm flutter pub get`, then commit the changes.

Do not edit generated files by hand.

### App icons

The logo masters are SVGs in `docs/brand/`. `apps/client/tool/generate_icons.sh` renders the Android launcher icons (legacy, adaptive, and themed) and the iOS asset catalog icons from them; it needs `rsvg-convert` and ImageMagick. The rendered PNGs are committed.

On iOS 26 and later the app icon is `ios/Runner/AppIcon.icon`, an Icon Composer file whose layers (back cards, front card, glyphs) get the Liquid Glass treatment. Xcode builds it and derives the icon for older iOS versions from it. Its layer SVGs repeat the geometry of `docs/brand/app-icon.svg`, so a change to the logo means updating both. Icon Composer on a Mac opens the file to preview or adjust it.

Each release channel has its own icon colour, so the installed build shows at a glance; only the coral changes:

| Icon | Channels | Colour (dark mode) | Android | iOS |
|---|---|---|---|---|
| Release | release | `#B84A38` (`#EF8C79`) | `ic_launcher` | `AppIcon` |
| Beta | beta, rc | `#2F7D6D` (`#7CC4B2`) | `ic_launcher_beta` | `AppIcon-Beta` |
| Dev | dev | `#3D63A8` (`#8FAEEA`) | `ic_launcher_dev` | `AppIcon-Dev` |
| Preview | preview | `#6E4C9E` (`#B49AE0`) | `ic_launcher_preview` | `AppIcon-Preview` |
| Local | local builds (no channel) | `#5A5F66` (`#A9AEB5`) | `ic_launcher_local` | `AppIcon-Local` |

`generate_icons.sh` renders the channel icons too, and writes the `AppIcon-<Channel>.icon` copies of `AppIcon.icon`: change only `AppIcon.icon` and rerun it. On Android, `build.gradle.kts` picks the icon from the `MEMUKI_CHANNEL` dart-define; on iOS, the fastlane `upload` lane's `icon` option sets it for store builds, and the Debug configuration uses `AppIcon-Local`.

### Changing the database schema

Every schema version is kept as a snapshot in `drift_schemas/`, and a test fails when the tables no longer match the snapshot of the current version. To change the schema:

1. Edit the tables in `lib/storage/` and increase `schemaVersion` in `lib/storage/database.dart`.
2. Run `fvm dart run drift_dev make-migrations`. It writes a snapshot of the new version, a typed steps file, and a migration test in `test/storage/generated_migrations/`.
3. Implement the step in `MemukiDatabase.upgradeSchema`.
4. Fill in the test data in the generated migration test and run the tests.

Upgrades run in a single transaction and are rejected if they leave foreign key violations. Storage does not depend on the scheduler, so a step that derives data from review history replays it through the `ReplayHistory` function the database is opened with (`historyReplay` from the services layer); `main.dart`, the developer CLI, and migration tests pass one. Native builds write a copy of the database (`memuki-v<old version>-<timestamp>.sqlite`) next to it before upgrading.

## Continuous integration

[`.github/workflows/client.yml`](../.github/workflows/client.yml) runs on every push to `main` and every pull request. Its jobs run only when `apps/client/`, `.fvmrc`, or the workflow itself changed; otherwise they are skipped.

| Job | Checks | Reproduce locally |
|---|---|---|
| Format, analyze, test | Formatting | `fvm dart format --output=none --set-exit-if-changed .` |
| | Generated code is up to date | `fvm dart run build_runner build`, then `git status` |
| | Analysis | `fvm flutter analyze` |
| | Tests | `fvm flutter test` |
| Linux build | Release build | `fvm flutter build linux --release` |

The Linux build runs only after the checks pass. CI reads the Flutter version from `.fvmrc`.

The **Client CI** job summarizes the run: it fails if any client job failed and passes if they succeeded or were skipped. Branch protection requires this one job, so pull requests that do not touch the client are not blocked waiting for skipped checks.

[`.github/workflows/compliance.yml`](../.github/workflows/compliance.yml) checks REUSE, dependency licences, and vulnerabilities on every pull request; the full licence scan runs weekly and on releases. See [Licence compliance](COMPLIANCE.md).

## Sync server

The sync server in `services/sync-server` needs Go (the version in its `go.mod`) and Docker for PostgreSQL. Commands run from `services/sync-server/`.

```sh
docker compose up -d   # local PostgreSQL and Dex, a test OIDC provider
MEMUKI_DEV_SIGNIN=1 MEMUKI_PUBLIC_URL=http://localhost:8080 MEMUKI_PROVIDERS_FILE=dev/providers.json \
  DATABASE_URL='postgres://memuki:memuki@localhost:5432/memuki?sslmode=disable' go run ./cmd/memuki-sync
```

The server listens on `:8080`; the account page is at <http://localhost:8080/account>. "Sign in with Dex" signs in as `test@example.com` with the password `password`. `MEMUKI_DEV_SIGNIN=1` adds a button that creates a test account without any provider. Passkeys work on `localhost` too, with the browser's or your phone's passkey manager.

```sh
TEST_DATABASE_URL=postgres://memuki:memuki@localhost:5432/memuki go test ./...
```

Without `TEST_DATABASE_URL`, tests that need the database are skipped.

The protocol is defined in `contracts/sync`. After changing a `.proto` file, run `contracts/sync/generate.sh`, which writes the Go code to `internal/syncpb` and the Dart code to `apps/client/lib/sync/proto`; both are committed and CI checks they are current. It needs `dart pub global activate protoc_plugin 25.1.0` once (with `fvm dart`).

To run the server in production, see [Self-hosting](SELF_HOSTING.md).

## Releases

The client and the sync server are versioned and released separately: every push to `main` makes a dev release, and the Release promote workflow moves a component to beta, rc, and release. See [Versioning and releases](VERSIONING.md).

## IDE setup

Point the IDE at the FVM-managed SDK, `.fvm/flutter_sdk` in the repository root, rather than a system Flutter installation. Otherwise the IDE may analyze and run with a different Flutter version.

### VS Code

Install the Dart and Flutter extensions, then add to `.vscode/settings.json` in the repository root:

```json
{
  "dart.flutterSdkPath": ".fvm/flutter_sdk"
}
```

Open `apps/client/` or the repository root as the workspace.

### Android Studio / IntelliJ IDEA

Install the Flutter plugin, then set **Settings → Languages & Frameworks → Flutter → Flutter SDK path** to `<repository>/.fvm/flutter_sdk`. Open `apps/client/` as the project.

## Troubleshooting

| Problem | Fix |
|---|---|
| `CMake was unable to find a build program` or `gtk+-3.0 not found` | Install the [system packages](#system-packages) for your distribution. |
| `flutter: command not found`, or the wrong Flutter version is used | Prefix commands with `fvm`, and run `fvm install` in the repository root. |
| `Target of URI hasn't been generated: 'router.g.dart'` or missing `$...Route` mixins | Run `fvm dart run build_runner build`. |
| A new string is missing from `AppLocalizations` | Run `fvm flutter pub get` to regenerate localizations. Check that the key and its `@key` description are in `app_en.arb`. |
| CI fails on generated code | See [Code generation](#code-generation). |
| Odd build errors after switching branches or upgrading Flutter | Run `fvm flutter clean && fvm flutter pub get`. |
