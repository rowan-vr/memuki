#!/usr/bin/env bash
# Tags a commit and creates its GitHub release, with notes from the component's
# commits since the previous tag. Used by release.yml and release-promote.yml.
# Usage: create-release.sh <component> <version> <commit> [from-tag]
# Needs GH_TOKEN and GITHUB_REPOSITORY.
set -euo pipefail

component=$1 version=$2 sha=$3 from=${4:-}
tag=$component-v$version
dir=$(dirname "$0")

notes=$("$dir/versions.sh" notes "$component" "$from" "$sha")
if [[ -n "$from" ]]; then
  notes="Changes since [$from](https://github.com/$GITHUB_REPOSITORY/releases/tag/$from):

${notes:-No feat, fix, perf, or revert commits in $component since then.}"
fi

flags=()
[[ "$version" == *-* ]] && flags=(--prerelease --latest=false)
gh release create "$tag" --repo "$GITHUB_REPOSITORY" --target "$sha" \
  --title "$component: v$version" --notes "$notes" "${flags[@]}" > /dev/null
echo "created $tag" >&2
