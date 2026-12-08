#!/bin/sh
# What `make release` does, so that a half-finished run can be run again.
#
#   plan.sh <commit to release> <commit vX.Y.Z points at, or empty> <none|draft|published>
#
# Prints the steps: create or publish (the release), then move (the major tag). A version tag on
# another commit fails: `gh release create --target` would be ignored and the major tag would move
# to a commit the version does not name.
set -eu

die() {
  echo "release: $*" >&2
  exit 1
}

[ -n "${1:-}" ] || die "no commit to release"
if [ -n "${2:-}" ] && [ "$2" != "$1" ]; then
  die "that version's tag is already on $2, not on $1; release the next version"
fi
case "${3:-}" in
  none) echo "create move" ;;
  draft) echo "publish move" ;;
  published)
    [ -n "${2:-}" ] || die "a published release without its tag"
    echo move
    ;;
  *) die "unknown release state '${3:-}'" ;;
esac
