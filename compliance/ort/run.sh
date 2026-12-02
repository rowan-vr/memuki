#!/usr/bin/env bash
# Runs the full ORT pipeline (analyze, scan, advise, evaluate, report) in the
# pinned ORT image. Used by .github/workflows/compliance-full.yml and locally.
#
#   compliance/ort/run.sh [output-dir]
#
# SCAN=false skips the ScanCode scan for a quick local check (pub packages then
# have no detected licence, so expect NO_LICENSE violations).
# Exits non-zero when the evaluator reports unresolved ERROR violations.
set -euo pipefail

image="ghcr.io/oss-review-toolkit/ort@sha256:fadf830125e7cfba5d54376809ea4763e88671802cbb83009d2fb3f3caeedc00" # 99.0.0
root=$(cd "$(dirname "$0")/../.." && pwd)
out=$(mkdir -p "${1:-$root/build/ort}" && cd "${1:-$root/build/ort}" && pwd)
# ORT's home: Flutter install, pub cache, and scan result storage. Cached in CI.
home=${ORT_HOME:-$HOME/.cache/memuki-ort}
mkdir -p "$home"

# ORT runs `flutter pub get` in the project, which rewrites .dart_tool with
# container paths, so it analyses a copy and leaves the checkout untouched.
src=$(mktemp -d)
trap 'rm -rf "$src"' EXIT
git -C "$root" ls-files -z --cached --others --exclude-standard |
  tar -C "$root" --null --ignore-failed-read -T - -cf - | tar -C "$src" -xf -

ort() {
  docker run --rm \
    -u "$(id -u):$(id -g)" \
    -e HOME=/home/ort \
    -e FLUTTER_VERSION="$(jq -r .flutter "$root/.fvmrc")-stable" \
    -v "$home:/home/ort" \
    -v "$src:/project" \
    -v "$out:/out" \
    "$image" \
    --info -c /project/compliance/ort/config.yml -P ort.forceOverwrite=true \
    "$@"
}

policy=(
  --rules-file /project/compliance/ort/evaluator.rules.kts
  --license-classifications-file /project/compliance/ort/license-classifications.yml
)

ort analyze -i /project -o /out -f YAML
result=/out/analyzer-result.yml

# Later failures must not prevent the SBOMs and notices from being written.
status=0
if [ "${SCAN:-true}" = true ]; then
  # Dependencies only: Memuki's own files are checked by `reuse lint`.
  ort scan -i "$result" -o /out -f YAML --package-types PACKAGE || status=$?
  [ -f "$out/scan-result.yml" ] && result=/out/scan-result.yml
fi

ort advise -i "$result" -o /out -f YAML -a OSV || status=$?
[ -f "$out/advisor-result.yml" ] && result=/out/advisor-result.yml

ort evaluate -i "$result" -o /out -f YAML "${policy[@]}" || status=$?
[ -f "$out/evaluation-result.yml" ] && result=/out/evaluation-result.yml

ort report -i "$result" -o /out/reports \
  -f CycloneDx,SpdxDocument,PlainTextTemplate,WebApp \
  --license-classifications-file /project/compliance/ort/license-classifications.yml

exit "$status"
