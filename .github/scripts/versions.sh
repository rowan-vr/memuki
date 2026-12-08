#!/usr/bin/env bash
# Works out release versions from git tags and branches, for release.yml and
# release-promote.yml. See docs/VERSIONING.md. Needs a full clone (fetch-depth
# 0) with the remote's release branches as refs/remotes/origin/release/*.
#
#   versions.sh push <component> <branch>
#       The version a push to main or a release branch releases, and the tag
#       its notes start from, as "version from-tag"; nothing when the push
#       releases nothing.
#   versions.sh promote <component> <beta|rc|release> [version]
#       What promoting releases: "branch version sha from-tag" lines as
#       key=value. beta cuts a new release branch from HEAD (main).
#   versions.sh notes <component> <from-tag> <commit>
#       Release notes in Markdown from the Conventional Commits that changed
#       the component's files since the tag (or since the start).
#   versions.sh next <component>
#       The X.Y.0 that main's dev releases build towards.
#
# A dev release's number is the number of commits on main since the newest
# release branch was cut (since the first commit before there is one), so it
# restarts with each new version.
set -euo pipefail

fail() {
  echo "versions.sh: $1" >&2
  exit 1
}

path() {
  case $1 in
    client) echo apps/client ;;
    sync) echo services/sync-server ;;
    *) fail "unknown component: $1" ;;
  esac
}

# Sorts versions low to high in SemVer order: a pre-release sorts before its
# release (1.2.0-rc.1 < 1.2.0), which plain `sort -V` gets wrong.
semver_sort() {
  sed 's/-/~/' | sort -V | sed 's/~/-/'
}

# Versions of a component's tags reachable from a commit, optionally matching
# a glob after the "v", lowest first.
versions_at() {
  git tag --merged "$2" --list "$1-v${3:-*}" | sed "s/^$1-v//" | semver_sort
}

# The newest tag of a component reachable from a commit, leaving out tags
# containing the optional third argument.
newest_tag() {
  git tag --merged "$2" --sort=-creatordate --list "$1-v*" | grep -vF -- "${3:-//}" | head -n 1 || true
}

# The newest release branch of a component, as X.Y; nothing when it has none.
newest_line() {
  git for-each-ref --format='%(refname:lstrip=4)' "refs/remotes/origin/release/$1-*" |
    sed "s/^$1-//" | sort -V | tail -n 1
}

next() {
  local line latest
  line=$(newest_line "$1")
  if [[ -n "$line" ]]; then
    echo "${line%.*}.$((${line#*.} + 1)).0"
    return
  fi
  latest=$(git tag --list "$1-v*" | sed "s/^$1-v//" | semver_sort | tail -n 1)
  if [[ -n "$latest" ]]; then
    latest=${latest%%-*}
    echo "${latest%.*}.0"
  else
    echo 0.1.0
  fi
}

# Whether a component's files changed between a tag and HEAD; true without a tag.
changed_since() {
  [[ -z "$2" ]] || ! git diff --quiet "$2" HEAD -- "$(path "$1")"
}

# The current stage of a release line: its highest version other than dev.
line_stage() {
  versions_at "$1" HEAD "$2.*" | grep -v -- '-dev\.' | tail -n 1 || true
}

# Increases the number of a pre-release: 1.2.0-beta.3 gives 1.2.0-beta.4.
bump_pre() {
  echo "${1%.*}.$((${1##*.} + 1))"
}

push() {
  local component=$1 branch=$2 from current line range=HEAD
  if [[ "$branch" == main ]]; then
    from=$(newest_tag "$component" HEAD)
    changed_since "$component" "$from" || return 0
    line=$(newest_line "$component")
    [[ -z "$line" ]] || range=$(git merge-base HEAD "origin/release/$component-$line")..HEAD
    echo "$(next "$component")-dev.$(git rev-list --count "$range") ${from:-}"
    return
  fi
  [[ "$branch" == "release/$component-"* ]] || return 0
  current=$(line_stage "$component" "${branch#"release/$component-"}")
  [[ "$current" == *-beta.* || "$current" == *-rc.* ]] || return 0
  changed_since "$component" "$component-v$current" || return 0
  echo "$(bump_pre "$current") $component-v$current"
}

promote() {
  local component=$1 stage=$2 version=${3:-} line branch current base from
  case $stage in
    beta)
      base=${version:-$(next "$component")}
      [[ "$base" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "not a version: $base"
      branch=release/$component-${base%.*}
      git show-ref --quiet "refs/remotes/origin/$branch" && fail "$branch already exists"
      from=$(newest_tag "$component" HEAD -dev.)
      echo "branch=$branch"
      echo "version=$base-beta.1"
      echo "sha=$(git rev-parse HEAD)"
      echo "from=$from"
      return
      ;;
    rc | release) ;;
    *) fail "unknown stage: $stage" ;;
  esac
  [[ -z "$version" ]] || fail "a version can only be given when promoting to beta"
  line=$(newest_line "$component")
  [[ -n "$line" ]] || fail "$component has no release branch; promote it to beta first"
  branch=release/$component-$line
  git switch --quiet --detach "origin/$branch"
  current=$(line_stage "$component" "$line")
  [[ -n "$current" ]] || fail "$branch has no beta, rc, or release"
  base=${current%%-*}
  if [[ "$stage" == rc ]]; then
    [[ "$current" == *-beta.* ]] || fail "$branch is at $current, not a beta"
    version=$base-rc.1
  elif [[ "$current" == *-* ]]; then
    version=$base
  else
    changed_since "$component" "$component-v$current" || fail "$branch has no changes since $current"
    version=${base%.*}.$((${base##*.} + 1))
  fi
  echo "branch=$branch"
  echo "version=$version"
  echo "sha=$(git rev-parse HEAD)"
  echo "from=$component-v$current"
}

notes() {
  local range=${2:+$2..}$3 type title lines
  for type in "feat:Features" "fix:Fixes" "perf:Performance" "revert:Reverts"; do
    title=${type#*:}
    type=${type%%:*}
    lines=$(git log --format='- %s (%h)' "$range" -- "$(path "$1")" | grep -E "^- $type(\(|!|:)" |
      sed -E "s/^- $type(\([^)]*\))?(!)?: /- \2/; s/^- !/- **Breaking:** /" || true)
    [[ -z "$lines" ]] || printf '### %s\n\n%s\n\n' "$title" "$lines"
  done
}

command=${1:-}
shift || true
case $command in
  push) push "$@" ;;
  promote) promote "$@" ;;
  notes) notes "$@" ;;
  next) next "$@" ;;
  *) fail "usage: versions.sh push|promote|notes|next ..." ;;
esac
