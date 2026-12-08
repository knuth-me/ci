#!/bin/sh
# Works out the version this commit releases and, with PUSH=true, tags it. Run in a checkout with
# every tag. The rules are version.sh.
#
# In:  PUSH, FLOOR, FLOOR_FILE, EVENT, PR_NUMBER, GH_TOKEN, GITHUB_REPOSITORY, GITHUB_SHA,
#      GITHUB_OUTPUT, GITHUB_STEP_SUMMARY. Out: version (X.Y.Z), tag (vX.Y.Z), level.
set -euf

fail() {
  echo "::error::$*"
  exit 1
}

here="$(dirname "$0")"

if [ "${PUSH:-false}" = true ] && [ "$EVENT" = pull_request ]; then
  fail "a pull request's commit is never tagged; call with push: false"
fi

# The labels are read into a variable first, so a failed call fails the step instead of reading as
# "no labels" (a patch). A commit pushed straight to the branch has no pull request: a patch.
if [ "$EVENT" = pull_request ]; then
  labels=$(gh api "repos/$GITHUB_REPOSITORY/issues/$PR_NUMBER/labels" --jq '.[].name')
else
  labels=$(gh api "repos/$GITHUB_REPOSITORY/commits/$GITHUB_SHA/pulls" \
    --jq '[.[] | select(.merged_at != null)][0].labels[]?.name')
fi

floor=${FLOOR:-0.1.0}
if [ -n "${FLOOR_FILE:-}" ]; then
  floor=$(sh "$here/version.sh" cargo-floor "$FLOOR_FILE")
fi

newline='
'
old_ifs=$IFS
IFS=$newline
# shellcheck disable=SC2086  # one label per line; split on newlines only, with globbing off.
level=$(sh "$here/version.sh" level $labels)
IFS=$old_ifs

tags=$(git tag --list 'v*')
head_tags=$(git tag --points-at HEAD --list 'v*')
version=$(printf '%s\n' "$tags" | HEAD_TAGS="$head_tags" sh "$here/version.sh" next "$level" "$floor")
tag="v$version"

{
  echo "version=$version"
  echo "tag=$tag"
  echo "level=$level"
} >> "$GITHUB_OUTPUT"
echo "Version **$tag** ($level)" >> "$GITHUB_STEP_SUMMARY"
echo "version $tag ($level)"

[ "${PUSH:-false}" = true ] || exit 0

if printf '%s\n' "$head_tags" | grep -qxF "$tag"; then
  echo "$tag is already on this commit; nothing to do."
  exit 0
fi
# Creating a ref never moves one: if another run took the number, this fails and a re-run takes the
# next.
gh api -X POST "repos/$GITHUB_REPOSITORY/git/refs" -f "ref=refs/tags/$tag" -f "sha=$GITHUB_SHA" > /dev/null ||
  fail "$tag could not be created. Either another run took the number (re-run this one) or the token lacks contents: write."
echo "Tagged $GITHUB_SHA as $tag"
