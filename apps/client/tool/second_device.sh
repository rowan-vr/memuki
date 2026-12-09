#!/usr/bin/env bash
# Runs a second copy of the Linux app as if it were another device, next to
# the usual one: its own data folder, its own D-Bus session (so the
# single-instance check doesn't hand off to the running app) and its own
# keyring in that session (so it has its own sync tokens and keys).
# Usage: tool/second_device.sh [--reset] [path/to/memuki]
#   --reset  forget the second device's data and keyring first
# Data: ${MEMUKI_SECOND_DEVICE:-~/.local/share/memuki-second-device}
# memuki:// links still go to the usual app: sign-in works through the
# loopback anyway, but bring the second window to the front by hand.
set -euo pipefail
cd "$(dirname "$0")/.."
data="${MEMUKI_SECOND_DEVICE:-$HOME/.local/share/memuki-second-device}"
if [ "${1:-}" = --reset ]; then rm -rf "$data"; shift; fi
binary="$(realpath "${1:-build/linux/x64/debug/bundle/memuki}")"
[ -x "$binary" ] || { echo "No app at $binary; build it first (fvm flutter build linux --debug)." >&2; exit 1; }
mkdir -p "$data"
# Run from a copy: `flutter run` rebuilds the bundle in place, and the app
# reads its assets from disk while it runs.
rm -rf "$data/bundle"
cp -a "$(dirname "$binary")" "$data/bundle"
binary="$data/bundle/$(basename "$binary")"
echo "Second device: $binary, data in $data"
# The keyring password only guards this test keyring.
XDG_DATA_HOME="$data" exec dbus-run-session -- sh -c '
  printf memuki | gnome-keyring-daemon --unlock --components=secrets >/dev/null
  exec "$0"' "$binary"
