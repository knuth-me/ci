#!/bin/sh
# `make release VERSION=1.x.y`: releases the head of main as vX.Y.Z and moves the major tag vX to
# it, which every caller on @vX picks up on its next run. DRY_RUN=1 prints the changes.
# A half-finished run can be run again (release/plan.sh).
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
# Prefix matches: vX finds vX and every vX.Y.Z.
refs=$(gh api "repos/{owner}/{repo}/git/matching-refs/tags/$major" --jq '.[].ref')
has_ref() { printf '%s\n' "$refs" | grep -qxF "refs/tags/$1"; }

tagged=
if has_ref "$tag"; then tagged=$(gh api "repos/{owner}/{repo}/commits/$tag" --jq .sha); fi
state=none
if draft=$(gh release view "$tag" --json isDraft --jq .isDraft 2> /dev/null); then
  if [ "$draft" = true ]; then state=draft; else state=published; fi
fi
steps=$(sh "$(dirname "$0")/plan.sh" "$sha" "$tagged" "$state")
echo "releasing $sha as $tag and moving $major to it ($steps)"

for step in $steps; do
  case "$step" in
    create) run gh release create "$tag" --target "$sha" --title "$tag" --generate-notes ;;
    publish) run gh release edit "$tag" --target "$sha" --draft=false ;;
    move)
      if has_ref "$major"; then
        run gh api -X PATCH "repos/{owner}/{repo}/git/refs/tags/$major" -f "sha=$sha" -F force=true
      else
        run gh api -X POST 'repos/{owner}/{repo}/git/refs' -f "ref=refs/tags/$major" -f "sha=$sha"
      fi
      ;;
  esac
done
