#!/usr/bin/env bash
# Checks versions.sh against a throwaway repository: bash versions_test.sh
set -euo pipefail

script=$(realpath "$(dirname "$0")/versions.sh")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
git init -q --bare remote.git
git clone -q remote.git repo 2> /dev/null
cd repo
git config user.email test@example.com
git config user.name test
git switch -q -c main

failures=0
check() {
  local got
  got=$("$script" "${@:2}" 2>&1 || true)
  if [[ "$got" != "$1" ]]; then
    echo "FAIL: versions.sh ${*:2}: expected '$1', got '$got'"
    failures=$((failures + 1))
  fi
}
commit() {
  mkdir -p "$(dirname "$1")"
  echo "$RANDOM" >> "$1"
  git add -A
  git commit -q -m "$2"
}
sync_remote() {
  git push -q origin --all 2> /dev/null
  git push -q origin --tags 2> /dev/null
  git fetch -q origin
}

commit apps/client/a "feat(client): first"
commit services/sync-server/a "feat(sync): first"
sync_remote
check "0.1.0-dev.2 " push sync main
git tag sync-v0.1.0-dev.1
git tag client-v0.1.0-dev.1

# Only a component with changes releases.
commit services/sync-server/a "fix(sync): something"
check "0.1.0-dev.3 sync-v0.1.0-dev.1" push sync main
check "" push client main
git tag sync-v0.1.0-dev.2
sync_remote
check "$(printf '### Fixes\n\n- something (%s)' "$(git rev-parse --short HEAD)")" notes sync sync-v0.1.0-dev.1 HEAD

# Promoting to beta cuts release/sync-0.1; main moves on to 0.2.0.
check "$(printf 'branch=release/sync-0.1\nversion=0.1.0-beta.1\nsha=%s\nfrom=' "$(git rev-parse HEAD)")" promote sync beta
git push -q origin HEAD:refs/heads/release/sync-0.1 2> /dev/null
git tag sync-v0.1.0-beta.1
sync_remote
check "0.2.0" next sync
commit services/sync-server/a "feat(sync): next"
check "0.2.0-dev.1 sync-v0.1.0-beta.1" push sync main

# Fixes on the branch release beta.2; promoting gives rc.1, then the release.
commit services/sync-server/a "fix(sync): more"
check "0.2.0-dev.2 sync-v0.1.0-beta.1" push sync main
git switch -q -c release/sync-0.1 sync-v0.1.0-beta.1
check "" push sync release/sync-0.1
commit services/sync-server/a "fix(sync): on the branch"
check "0.1.0-beta.2 sync-v0.1.0-beta.1" push sync release/sync-0.1
git tag sync-v0.1.0-beta.2
sync_remote
check "$(printf 'branch=release/sync-0.1\nversion=0.1.0-rc.1\nsha=%s\nfrom=sync-v0.1.0-beta.2' "$(git rev-parse HEAD)")" promote sync rc
git switch -q release/sync-0.1
git tag sync-v0.1.0-rc.1
commit services/sync-server/a "fix(sync): in rc"
check "0.1.0-rc.2 sync-v0.1.0-rc.1" push sync release/sync-0.1
git tag sync-v0.1.0-rc.2
sync_remote
check "versions.sh: release/sync-0.1 is at 0.1.0-rc.2, not a beta" promote sync rc
git switch -q release/sync-0.1
check "$(printf 'branch=release/sync-0.1\nversion=0.1.0\nsha=%s\nfrom=sync-v0.1.0-rc.2' "$(git rev-parse HEAD)")" promote sync release
git switch -q release/sync-0.1
git tag sync-v0.1.0
sync_remote

# After the release, pushes release nothing until a patch is promoted.
git switch -q release/sync-0.1
check "versions.sh: release/sync-0.1 has no changes since 0.1.0" promote sync release
git switch -q release/sync-0.1
commit services/sync-server/a "fix(sync): patch"
check "" push sync release/sync-0.1
sync_remote
check "$(printf 'branch=release/sync-0.1\nversion=0.1.1\nsha=%s\nfrom=sync-v0.1.0' "$(git rev-parse HEAD)")" promote sync release

# A major version is given when promoting to beta.
git switch -q main
check "$(printf 'branch=release/sync-1.0\nversion=1.0.0-beta.1\nsha=%s\nfrom=sync-v0.1.0-beta.1' "$(git rev-parse HEAD)")" promote sync beta 1.0.0
git push -q origin HEAD:refs/heads/release/sync-1.0 2> /dev/null
git fetch -q origin
check "versions.sh: release/sync-1.0 already exists" promote sync beta 1.0.0
check "versions.sh: a version can only be given when promoting to beta" promote sync rc 1.0.0

if ((failures)); then exit 1; fi
echo "versions.sh: all checks passed"
