#!/usr/bin/env bash
# Generates the Go and Dart code for the sync protocol. Needs Go and
# `dart pub global activate protoc_plugin 25.1.0`.
set -euo pipefail
# Use the repository's fvm Flutter SDK for Dart when there is one.
root="$(cd "$(dirname "$0")/../.." && pwd)"
[ -d "$root/.fvm/flutter_sdk/bin" ] && PATH="$root/.fvm/flutter_sdk/bin:$PATH"
cd "$(dirname "$0")/../../services/sync-server"
go run github.com/bufbuild/buf/cmd/buf@v1.76.0 generate ../../contracts/sync --template ../../contracts/sync/buf.gen.yaml
