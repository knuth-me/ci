#!/bin/sh
# The version rules, with no git and no network: the caller supplies the tags.
#
#   version.sh level [label...]      patch, minor or major, from a pull request's labels
#   version.sh next <level> <floor>  X.Y.Z of the next release. Stdin: every tag, one per line.
#                                    HEAD_TAGS: the tags on the commit being released.
#   version.sh cargo-floor <file>    the version in a Cargo.toml's [package] or [workspace.package]
#
# next: the highest vX.Y.Z tag bumped by the level, never below the floor; with no such tag, the
# floor. A commit that already carries a vX.Y.Z tag (a re-run) keeps that version.
set -euf

die() {
  echo "version.sh: $*" >&2
  exit 1
}

semver='^[0-9][0-9]*\.[0-9][0-9]*\.[0-9][0-9]*$'

# The highest X.Y.Z among the vX.Y.Z tags on stdin (nothing when there are none).
releases() { sed -n 's/^v//p' | { grep "$semver" || true; }; }
highest() { sort -t. -k1,1n -k2,2n -k3,3n | tail -n 1; }

level() {
  result="patch"
  for label in "$@"; do
    case "$label" in
      release:major) result=major ;;
      release:minor) [ "$result" = major ] || result=minor ;;
    esac
  done
  echo "$result"
}

next() {
  case "$1" in patch | minor | major) ;; *) die "unknown level '$1' (patch, minor or major)" ;; esac
  printf '%s\n' "$2" | grep -q "$semver" || die "the floor '$2' is not X.Y.Z"
  here=$(printf '%s\n' "${HEAD_TAGS:-}" | releases | highest)
  if [ -n "$here" ]; then
    echo "$here"
    return
  fi
  latest=$(releases | highest)
  if [ -z "$latest" ]; then
    echo "$2"
    return
  fi
  IFS=. read -r major minor patch << EOF
$latest
EOF
  case "$1" in
    major) candidate="$((major + 1)).0.0" ;;
    minor) candidate="$major.$((minor + 1)).0" ;;
    patch) candidate="$major.$minor.$((patch + 1))" ;;
  esac
  printf '%s\n%s\n' "$candidate" "$2" | highest
}

cargo_floor() {
  [ -f "$1" ] || die "no such file: $1"
  found=$(awk '
    { sub(/\r$/, "") }
    /^\[/ { in_package = ($0 == "[package]" || $0 == "[workspace.package]") }
    in_package && /^version = "/ { sub(/^version = "/, ""); sub(/".*$/, ""); print; exit }' "$1" |
    sed 's/[-+].*$//')
  printf '%s\n' "$found" | grep -q "$semver" || die "no X.Y.Z version in $1"
  echo "$found"
}

command=${1:-}
[ $# -eq 0 ] || shift
case "$command" in
  level) level "$@" ;;
  next) next "${1:-}" "${2:-}" ;;
  cargo-floor) cargo_floor "${1:-}" ;;
  *) die "usage: version.sh level [label...] | next <level> <floor> | cargo-floor <file>" ;;
esac
