#!/usr/bin/env bash
# Commits the working tree's changes to a branch and opens a pull request for
# them, for the release workflows. Usage: open-pr.sh <base> <branch> <title> <body>
#
# Pull requests made with GITHUB_TOKEN start no workflows, so this starts the
# checks the ruleset waits for (CodeQL) and the compliance checks itself.
# Needs GH_TOKEN, and contents, pull-requests, and actions write permissions.
set -euo pipefail
base=$1 branch=$2 title=$3 body=$4

if git diff --quiet; then
  echo "No changes for $branch"
  exit 0
fi

git config user.name "github-actions[bot]"
git config user.email "41898283+github-actions[bot]@users.noreply.github.com"
git switch -qC "$branch"
git commit -qam "$title"
git push -qf origin "$branch"

if [[ -z "$(gh pr list --repo "$GITHUB_REPOSITORY" --head "$branch" --state open --json number --jq '.[].number')" ]]; then
  gh pr create --repo "$GITHUB_REPOSITORY" --base "$base" --head "$branch" --title "$title" --body "$body"
fi
"$(dirname "$0")/run-checks.sh" "$branch"
