#!/usr/bin/env bash
# Self-check of check-licences.sh: allowed licences in any case and simple
# expressions pass, unknown ones warn, others fail, build tools are skipped.
set -euo pipefail
cd "$(dirname "$0")/../.."
check=compliance/dependency-review/check-licences.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

add() { printf '{"change_type":"added","ecosystem":"pub","name":"p","version":"1","license":%s}' "$1"; }

for licence in '"mit"' '"bsd-3-clause"' '"(gpl-3.0-only OR mit)"' '"MIT AND Apache-2.0"' null '"NOASSERTION"'; do
  echo "[$(add "$licence")]" > "$tmp/c.json"
  "$check" "$tmp/c.json" > /dev/null || { echo "expected $licence to pass"; exit 1; }
done
for licence in '"gpl-3.0-only"' '"mit and gpl-2.0-only"'; do
  echo "[$(add "$licence")]" > "$tmp/c.json"
  if "$check" "$tmp/c.json" > /dev/null; then echo "expected $licence to fail"; exit 1; fi
done
echo '[{"change_type":"removed","ecosystem":"pub","name":"p","version":"1","license":"gpl-3.0-only"}]' > "$tmp/c.json"
"$check" "$tmp/c.json" > /dev/null || { echo "expected a removed package to be ignored"; exit 1; }
echo '[{"change_type":"added","manifest":"apps/client/Gemfile.lock","ecosystem":"rubygems","name":"p","version":"1","license":"Ruby"}]' > "$tmp/c.json"
"$check" "$tmp/c.json" > /dev/null || { echo "expected a build-tool package to be skipped"; exit 1; }
echo "check-licences.sh: all cases behave"
