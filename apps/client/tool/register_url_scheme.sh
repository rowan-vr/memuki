#!/usr/bin/env bash
# Registers a Linux build as the handler of memuki:// links, which bring the
# running app to the front (for example after signing in to sync in the
# browser). Installed packages register the scheme themselves; this is for
# development builds. Usage: tool/register_url_scheme.sh [path/to/memuki]
set -euo pipefail
cd "$(dirname "$0")/.."
binary="$(realpath "${1:-build/linux/x64/debug/bundle/memuki}")"
[ -x "$binary" ] || { echo "No app at $binary; build it first (fvm flutter build linux --debug)." >&2; exit 1; }
dir="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
mkdir -p "$dir"
cat > "$dir/net.memuki.memuki.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Memuki
Exec="$binary" %u
Terminal=false
Categories=Education;
MimeType=x-scheme-handler/memuki;
StartupWMClass=net.memuki.memuki
DESKTOP
update-desktop-database "$dir" 2>/dev/null || true
xdg-mime default net.memuki.memuki.desktop x-scheme-handler/memuki
echo "memuki:// now opens $binary"
