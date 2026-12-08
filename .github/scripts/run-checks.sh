#!/usr/bin/env bash
# Starts the pull request checks on a branch whose pull request was made with
# GITHUB_TOKEN, which starts no workflows itself. A manual run is the one
# trigger GITHUB_TOKEN may use. Usage: run-checks.sh <branch> [workflow...]
# Without workflows, runs CodeQL (which the ruleset waits for) and Compliance.
# Needs GH_TOKEN with actions write permission.
set -euo pipefail
branch=$1
shift
workflows=("$@")
[[ ${#workflows[@]} -gt 0 ]] || workflows=(codeql.yml compliance.yml)
for workflow in "${workflows[@]}"; do
  gh workflow run "$workflow" --repo "$GITHUB_REPOSITORY" --ref "$branch"
done
