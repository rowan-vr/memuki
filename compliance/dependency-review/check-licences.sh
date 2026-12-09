#!/usr/bin/env bash
# Checks the licences of the dependencies a pull request adds against the
# policy's `allow` category. GitHub's dependency graph gives licences in lower
# case (`mit`, `bsd-3-clause`), which dependency-review-action rejects as
# invalid SPDX, so they are matched to the policy's ids ignoring case.
#
# A licence that matches no allowed id fails the check. A missing or unknown
# one (NOASSERTION, other) only warns: the ORT scan decides those. Packages
# from build-tool manifests are skipped: they never ship (docs/COMPLIANCE.md).
#
# Usage: check-licences.sh <changes.json> [license-classifications.yml]
# <changes.json> is dependency-review-action's `dependency-changes` output.
set -euo pipefail

changes=$1
policy=${2:-compliance/ort/license-classifications.yml}

# Tools run only in CI, not part of any build output. Keep in step with the
# path excludes in .ort.yml.
build_only='["apps/client/Gemfile.lock"]'

allowed=$(yq -o=json '[.categorizations[] | select(.categories[] == "allow") | .id]' "$policy")

jq -r --argjson allowed "$allowed" --argjson build_only "$build_only" '
  ($allowed | map({key: ascii_downcase, value: true}) | from_entries) as $ids
  | def allowed: gsub("[()]"; "") | ltrimstr(" ") | rtrimstr(" ") | $ids[.] == true;
  .[]
  | select(.change_type == "added")
  | select(.manifest as $m | $build_only | index($m) | not)
  | "\(.ecosystem)/\(.name)@\(.version)" as $package
  | (.license // "") as $licence
  | ($licence | ascii_downcase | gsub("\\s+"; " ")) as $l
  | if ($l | test("^ ?(noassertion|other)? ?$")) then
      "warn\t\($package)\tno licence known; the ORT scan checks it"
    # An OR expression needs one allowed choice; one with AND needs every part.
    elif (if ($l | test(" and ")) then [$l | splits(" and | or ")] | all(allowed)
          else [$l | splits(" or ")] | any(allowed) end) then
      "ok\t\($package)\t\($licence)"
    else
      "fail\t\($package)\t\($licence) is not in the allow category"
    end
' "$changes" | {
  status=0
  while IFS=$'\t' read -r result package message; do
    case $result in
      ok) echo "$package: $message" ;;
      warn) echo "::warning::$package: $message" ;;
      fail) echo "::error::$package: $message"; status=1 ;;
    esac
  done
  exit $status
}
