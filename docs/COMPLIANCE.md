# Licence compliance and supply-chain security

Memuki's code is licensed under AGPL-3.0-or-later. Contributors sign the [CLA](../CLA.md), which lets the maintainer also distribute their contributions under other terms, including through app stores. The CLA covers contributions only. Third-party dependencies, native libraries, codecs, fonts, and dictionaries keep their own licences, and every one of them must allow the ways Memuki is distributed.

This document describes the licence policy, the checks that enforce it, and how to handle a finding.

## Checks

| Check | Runs on | Workflow | What it does |
|---|---|---|---|
| REUSE | Every pull request and push to `main` | [`compliance.yml`](../.github/workflows/compliance.yml) | Every file has copyright and licence information (`REUSE.toml`). |
| Dependency review | Every pull request | `compliance.yml` | Fails on dependencies that the pull request adds with a high or critical vulnerability, or with a licence outside the policy's `allow` category. |
| Trivy | Every pull request and push to `main` | `compliance.yml` | Fixable high and critical vulnerabilities in lockfiles, committed secrets, and Dockerfile and infrastructure misconfigurations. |
| ORT | Weekly, on each release, on demand, and on pull requests and pushes to `main` that change a `pubspec.lock` or `go.sum`, or the policy | [`compliance-full.yml`](../.github/workflows/compliance-full.yml) | Analyses every direct and transitive dependency and the [bundled components](#bundled-components), scans the source of every distributed dependency with ScanCode, checks the results against the policy, queries OSV for vulnerabilities, and generates SBOMs and third-party notices. |
| Trivy (full) | Same as ORT | `compliance-full.yml` | All severities plus Trivy's licence detection, uploaded to code scanning. |

Pull request checks take seconds to minutes. The first ORT scan takes over an hour, so it runs on a schedule and only on pull requests that change a `pubspec.lock` or `go.sum`, or the policy (`.ort.yml`, `REUSE.toml`, `compliance/`, or its workflow). Scan results are cached by package version, so later runs scan only new or changed dependencies. The cache is saved even when a run reports violations, and runs on `main` keep a cache that every pull request can restore.

Dependency review learns licences from GitHub's dependency graph, which gives pub licences in lower case (`mit`) or not at all. `dependency-review-action` rejects lower-case ids as invalid SPDX, so it checks vulnerabilities only, and [`compliance/dependency-review/check-licences.sh`](../compliance/dependency-review/check-licences.sh) checks licences: it matches each added dependency's licence to the policy's ids ignoring case, and fails on any outside the `allow` category. A missing or unknown licence only warns; ORT is the authoritative check.

## Licence policy

The policy is [`compliance/ort/license-classifications.yml`](../compliance/ort/license-classifications.yml). Every licence is in one of three categories:

| Category | Meaning | Examples |
|---|---|---|
| `allow` | Compatible with AGPL-3.0-or-later and with app store distribution. | MIT, BSD-3-Clause, Apache-2.0, ISC, Zlib, MPL-2.0, OFL-1.1 (fonts), SQLite's blessing |
| `review` | Usable only with a documented, package-specific exception. | GPL-3.0, AGPL-3.0, LGPL, CC-BY-SA (dictionary data) |
| `deny` | Not allowed in anything Memuki distributes. | GPL-2.0-only, non-commercial and no-derivatives Creative Commons, source-available licences, FFmpeg non-free builds |

A licence that is in none of the three categories fails the check (`UNCLASSIFIED_LICENSE`) until it is classified. A dependency with no licence information fails (`NO_LICENSE`): missing metadata never makes a dependency permitted. Licence text that ScanCode finds but cannot identify (`NOASSERTION`, usually a reference such as "see LICENSE") is reported as a warning (`UNIDENTIFIED_LICENSE`) for a reviewer to check.

Only files that reach a build count. The scan ignores package folders that are never compiled or bundled (`test/`, `example/`, `tool/`, `benchmark/`, `doc/`, `bin/`, `extension/`, and READMEs and changelogs); see `ignorePatterns` in [`compliance/ort/config.yml`](../compliance/ort/config.yml). Memuki's own files are checked by REUSE, not scanned.

The dependency review licence check reads its allow list from the same file, so the two checks cannot drift apart.

### Distribution channels

Memuki is distributed in two ways with different requirements:

- **AGPL distribution** (source, Linux, and other builds under the AGPL). A dependency's licence must be compatible with AGPL-3.0-or-later. GPL-3.0 and AGPL-3.0 code is compatible, but it is in `review` because third-party copyleft cannot be licensed under the CLA's additional terms.
- **App stores** (Apple App Store, App Clips, and similar). Store terms add restrictions that conflict with the GPL family. LGPL also conflicts, because users must be able to relink the app against a modified library. Licences with these terms are also in the `app-store-incompatible` category. The `APP_STORE_INCOMPATIBLE` rule reports them as warnings so that they stay out of app store builds even after they have an exception for AGPL distribution.

### Distributed and build-time dependencies

Only what ships to users must satisfy the policy. [`.ort.yml`](../.ort.yml) excludes scopes that do not ship:

- Pub `dev_dependencies`: code generators, linters, and test packages.
- `build` scope in `compliance/bundled`: tools used only while building.
- `provided` scope in `compliance/bundled`: system libraries loaded at runtime but not distributed, such as GStreamer and GTK on Linux.
- `apps/client/Gemfile` and `Gemfile.lock`: fastlane and its gems, which sign and upload store builds in CI. The pull request licence check skips them too.

The sync server's Go modules (`services/sync-server/go.sum`) are compiled into the server binary that self-hosters run, so they are distributed like the client's pub packages. Tools run with `go run` or `go tool`, such as the protocol code generators, are not part of the binary.

Excluded dependencies still appear in the analysis and the SBOMs. A denied licence in an excluded scope is reported as a warning.

## Bundled components

Some components never appear in `pubspec.lock`. Plugins download them in CMake or Gradle, compile them in build hooks, or link them from the system. Files bundled from the repository, such as fonts, are not pub packages either. They are listed by hand as SPDX documents, which ORT reads alongside the pub packages:

| File | Contents |
|---|---|
| [`compliance/bundled/native.spdx.yml`](../compliance/bundled/native.spdx.yml) | Native libraries and codecs: Flutter engine, SQLite, mimalloc, libmpv, GStreamer, GTK, libsecret |
| [`compliance/bundled/assets.spdx.yml`](../compliance/bundled/assets.spdx.yml) | Fonts, icon fonts, logos, and the recovery key word list |

Each entry records its exact version and source, how it reaches users (`DYNAMIC_LINK` or `STATIC_LINK` when bundled, `PROVIDED_DEPENDENCY_OF` when loaded from the system, `BUILD_DEPENDENCY_OF` when used only while building), and a `licenseConcluded` from reviewing that exact artifact. Concluded entries are not scanned.

Update these files when:

- a plugin is added, removed, or upgraded and changes what native code it downloads or links;
- a packaging format bundles a library that was previously system-provided (for example a Flatpak bundling libmpv moves it from `provided` to `DYNAMIC_LINK`);
- a font, image, sound, or other asset is added to the app.

Dictionary packages are built and distributed separately from the app. Each one carries its own licence and attribution metadata; see [ARCHITECTURE.md](ARCHITECTURE.md#licensing). When the dictionary package builders are added, each built package gets its own SPDX document.

### Windows video

Memuki does not depend on `media_kit_libs_windows_video`. Its latest version (1.0.11) bundles a 2023-09-24 libmpv build whose FFmpeg was configured with `--enable-gpl --enable-nonfree` (media-kit/libmpv-win32-video-build@f5a6f87, `packages/ffmpeg.cmake`). FFmpeg states that non-free builds cannot be redistributed. The upstream build configuration switched to `--disable-gpl --disable-nonfree` in January 2024, but no release has been published since.

Video on Windows is tracked in [#205](https://github.com/rowan-vr/memuki/issues/205) and needs one of:

- a libmpv built from the current LGPL configuration, bundled as a replaceable DLL (`review`: needs a dynamic-linking exception, and stays out of app store builds);
- a video_player implementation that uses the operating system's media framework.

Either way, add the result to `native.spdx.yml` before the Windows runner ships.

## Exceptions

An exception is a resolution in [`.ort.yml`](../.ort.yml) that names one package and gives a reason. Never write a pattern that matches more than one package.

```yaml
resolutions:
  rule_violations:
    - message: "Pub::some_package:1\\.2\\.3 is distributed under LGPL-2\\.1-or-later, which needs a documented exception\\."
      reason: "DYNAMIC_LINKAGE_EXCEPTION"
      comment: >-
        Loaded as a shared library on Linux only; not part of app store builds. Users can replace the library.
        Reviewed 2026-12-02.
```

`reason` is one of ORT's [rule violation reasons](https://oss-review-toolkit.org/ort/docs/configuration/resolutions#resolving-policy-rule-violations). Include the version in `message`, so an upgrade requires a new review.

Corrections to wrong or missing metadata (for example a package whose licence ScanCode cannot detect) go in `curations` in `.ort.yml`, with a comment that links the evidence:

```yaml
curations:
  packages:
    - id: "Pub::some_package:1.2.3"
      curations:
        comment: "LICENSE file is BSD-3-Clause, see https://github.com/example/some_package/blob/v1.2.3/LICENSE"
        concluded_license: "BSD-3-Clause"
```

To change the policy itself, move a licence between categories in `license-classifications.yml` with a comment explaining why.

## SBOMs and notices

Every ORT run produces, in the `ort-results` workflow artifact under `reports/`:

- `bom.spdx.json` and `bom.spdx.yml`: SPDX 2.3 SBOM
- `bom.cyclonedx.json` and `bom.cyclonedx.xml`: CycloneDX 1.6 SBOM
- `NOTICE_DEFAULT`: third-party licence notices
- `scan-report-web-app.html`: interactive report of all findings

When a component is released, the SBOMs and notices are attached to its release (see [Versioning and releases](VERSIONING.md)).

Flutter also embeds the licences of the engine and of every pub package in each build as the `NOTICES` asset, shown by `showLicensePage`.

## REUSE

[`REUSE.toml`](../REUSE.toml) declares copyright and licence for every file. By default files are `AGPL-3.0-or-later`, copyright "Memuki contributors". Third-party files have their own entries with their upstream copyright and licence. Licence texts are in `LICENSES/`.

When adding a third-party file (a font, an image, vendored code), add an entry for it to `REUSE.toml` with its upstream copyright and licence, and the licence text to `LICENSES/` if it is new. Never let third-party files fall under the default entry. Check locally with:

```sh
docker run --rm -v "$PWD:/data" fsfe/reuse:6.2.0 lint
```

## Running ORT locally

Requires Docker and `jq`:

```sh
compliance/ort/run.sh            # full run, results in build/ort
SCAN=false compliance/ort/run.sh # skip the ScanCode scan
```

The first full run downloads Flutter and scans every dependency, which takes a long time. Results are cached in `~/.cache/memuki-ort`.

## Pinned versions

Every GitHub Action is pinned to a full commit SHA, with the version in a comment. ORT, Trivy, and REUSE run from Docker images pinned by digest. To upgrade one, pick a release that has been out for at least two weeks, check its release notes and security advisories, and update the SHA or digest and the comment together.

Trivy's GitHub Actions and some Trivy releases were compromised in March 2026 ([GHSA-69fq-xp46-6x23](https://github.com/aquasecurity/trivy/security/advisories/GHSA-69fq-xp46-6x23)). Memuki runs Trivy from its official image by digest rather than through those actions.
