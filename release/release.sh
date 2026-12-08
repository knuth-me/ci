#!/bin/sh
# `make release VERSION=1.x.y`: releases the head of main as vX.Y.Z and moves the major tag vX to
# it, which every caller on @vX picks up on its next run. DRY_RUN=1 prints the two changes.
set -eu

fail() {
  echo "release: $*" >&2
  exit 1
}

version=${1:-}
printf '%s\n' "$version" | grep -q '^[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*$' || fail "usage: make release VERSION=X.Y.Z"
tag="v$version"
major="v${version%%.*}"

run() {
  if [ "${DRY_RUN:-}" = 1 ]; then echo "would run: $*"; else "$@"; fi
}

sha=$(gh api 'repos/{owner}/{repo}/commits/main' --jq .sha)
refs=$(gh api "repos/{owner}/{repo}/git/matching-refs/tags/$major" --jq '.[].ref')
echo "releasing $sha as $tag and moving $major to it"

run gh release create "$tag" --target "$sha" --title "$tag" --generate-notes
if printf '%s\n' "$refs" | grep -qxF "refs/tags/$major"; then
  run gh api -X PATCH "repos/{owner}/{repo}/git/refs/tags/$major" -f "sha=$sha" -F force=true
else
  run gh api -X POST 'repos/{owner}/{repo}/git/refs' -f "ref=refs/tags/$major" -f "sha=$sha"
fi
