#!/bin/sh
# Publishes the files in DIR as the GitHub release vVERSION of the commit, with SHA256SUMS.
# A re-run uploads the files again over the old ones; a tag already on another commit stops it.
#
# In: VERSION (X.Y.Z), DIR, TITLE, GH_TOKEN, GITHUB_REPOSITORY, GITHUB_SHA, GITHUB_SERVER_URL,
#     GITHUB_STEP_SUMMARY.
set -eu

fail() {
  echo "::error::$*"
  exit 1
}

printf '%s\n' "$VERSION" | grep -q '^[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*$' || fail "version '$VERSION' is not X.Y.Z"
tag="v$VERSION"

[ -n "$(ls -A "$DIR" 2> /dev/null)" ] || fail "there is nothing to publish in $DIR"
(
  cd "$DIR"
  sums=$(sha256sum -- *)
  printf '%s\n' "$sums" | grep -v '  SHA256SUMS$' > SHA256SUMS
  cat SHA256SUMS
)

# matching-refs answers with an empty list for a tag that is not there, so a failed call is a failure
# and not "no such tag". It matches by prefix, hence the exact comparison.
refs=$(gh api "repos/$GITHUB_REPOSITORY/git/matching-refs/tags/$tag" --jq '.[].ref')
if printf '%s\n' "$refs" | grep -qxF "refs/tags/$tag"; then
  tagged=$(gh api "repos/$GITHUB_REPOSITORY/commits/$tag" --jq .sha)
  [ "$tagged" = "$GITHUB_SHA" ] || fail "$tag already points at $tagged, not this run's commit $GITHUB_SHA"
fi

state=none
if draft=$(gh release view "$tag" --repo "$GITHUB_REPOSITORY" --json isDraft --jq .isDraft 2> /dev/null); then
  if [ "$draft" = true ]; then state=draft; else state=published; fi
fi
steps=$(sh "$(dirname "$0")/plan.sh" "$state")
for step in $steps; do
  case "$step" in
    create)
      gh release create "$tag" "$DIR"/* --repo "$GITHUB_REPOSITORY" --target "$GITHUB_SHA" \
        --title "${TITLE:-$tag}" --generate-notes --latest
      ;;
    upload) gh release upload "$tag" "$DIR"/* --repo "$GITHUB_REPOSITORY" --clobber ;;
    # A draft has no tag yet and may name an older commit.
    publish)
      gh release edit "$tag" --repo "$GITHUB_REPOSITORY" --target "$GITHUB_SHA" --draft=false --latest
      ;;
  esac
done
echo "Released [$tag]($GITHUB_SERVER_URL/$GITHUB_REPOSITORY/releases/tag/$tag)" >> "$GITHUB_STEP_SUMMARY"
