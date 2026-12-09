#!/bin/sh
# `make test`: the picker against saved runner lists, the version rules, and the publish and release
# plans. No network, no token and no repository: RUNNERS_FILE stands where the API answer would,
# tags are fed on stdin and release states are arguments.
#
# One file per picker case, tests/pick/<case>.json:
#   env      variables for the picker (PLATFORMS, FALLBACKS, GH_TOKEN, *_LABEL, RUNNER_NAME)
#   pages    the answer of GET /repos/{owner}/{repo}/actions/runners, one entry per page
#   later    the answer of every read after the first, where it differs, one entry per page
#   runners  the `runners` output expected; `first` names the platform the single outputs describe
#   fails    true: the picker must exit 1 and write no output
#   log      text that must appear in what the picker prints

root=$(cd "$(dirname "$0")/.." && pwd) || exit 1
tmp=$(mktemp -d "${TMPDIR:-/tmp}/ci-test.XXXXXX") || exit 1
trap 'rm -rf "$tmp"' EXIT

passes=0
failures=0
ok() { passes=$((passes + 1)); echo "  ok    $*"; }
bad() { failures=$((failures + 1)); echo "  FAIL  $*"; }

echo "picker"
for file in "$root"/tests/pick/*.json; do
  name=${file##*/}
  name=${name%.json}
  : > "$tmp/out"
  : > "$tmp/summary"
  jq -c '.pages // [] | .[]' "$file" > "$tmp/runners.json" || { bad "$name: not JSON"; continue; }
  jq -c '.later // .pages // [] | .[]' "$file" > "$tmp/later.json"
  jq -r '.env // {} | to_entries[] | "\(.key)=\(.value | @sh)"' "$file" > "$tmp/env"
  (
    GH_TOKEN=test-token
    RUNNERS_FILE="$tmp/runners.json"
    RUNNERS_FILE_LATER="$tmp/later.json"
    RECHECK_SECONDS=0
    GITHUB_REPOSITORY=example/repository
    GITHUB_OUTPUT="$tmp/out"
    GITHUB_STEP_SUMMARY="$tmp/summary"
    PLATFORMS=linux-x64
    FALLBACKS=
    POOL_LABEL=homelab
    ARC_LABEL=arc-k3s
    K3SM_LABEL=arc-k3sm-macos
    # Set on a real runner, where these tests also run.
    RUNNER_NAME=
    # shellcheck source=/dev/null  # written above from the case file.
    . "$tmp/env"
    export GH_TOKEN RUNNERS_FILE GITHUB_REPOSITORY GITHUB_OUTPUT GITHUB_STEP_SUMMARY
    export PLATFORMS FALLBACKS POOL_LABEL ARC_LABEL K3SM_LABEL RUNNER_NAME
    export RUNNERS_FILE_LATER RECHECK_SECONDS
    exec sh "$root/pick/pick.sh"
  ) > "$tmp/log" 2>&1
  status=$?

  problem=
  if jq -e '.fails == true' "$file" > /dev/null; then
    [ "$status" -eq 1 ] || problem="exited $status, expected 1"
    [ ! -s "$tmp/out" ] || problem="a failed pick wrote outputs"
  else
    jq -r '"runners=\(.runners | tojson)",
           "runner=\(.runners[.first].runs_on | tojson)",
           "where=\(.runners[.first].where)",
           "available=\(.runners[.first].available)"' "$file" > "$tmp/expected"
    if [ "$status" -ne 0 ]; then
      problem="exited $status, expected 0"
    elif ! diff "$tmp/expected" "$tmp/out" > "$tmp/diff" 2>&1; then
      problem="output differs (< expected, > got): $(cat "$tmp/diff")"
    fi
  fi
  if [ -z "$problem" ]; then
    jq -r '.log // [] | .[]' "$file" > "$tmp/wanted"
    while IFS= read -r line; do
      grep -qF -- "$line" "$tmp/log" || { problem="the log lacks: $line"; break; }
    done < "$tmp/wanted"
  fi

  if [ -z "$problem" ]; then ok "$name"; else
    bad "$name: $problem"
    sed 's/^/        | /' "$tmp/log"
  fi
done

echo "version"
version="$root/tag/version.sh"
check() { # <name> <wanted> <got>
  if [ "$2" = "$3" ]; then ok "$1"; else bad "$1: wanted '$2', got '$3'"; fi
}
level() { sh "$version" level "$@" 2> /dev/null || echo failed; }
next() { # <level> <floor> <tags on this commit> <every tag>
  printf '%s\n' "$4" | tr ' ' '\n' |
    HEAD_TAGS=$(printf '%s\n' "$3" | tr ' ' '\n') sh "$version" next "$1" "$2" 2> /dev/null || echo failed
}
floor() { sh "$version" cargo-floor "$1" 2> /dev/null || echo failed; }

check "level: no labels is a patch" patch "$(level)"
check "level: other labels are a patch" patch "$(level bug docs)"
check "level: release:minor" minor "$(level bug release:minor)"
check "level: major wins over minor" major "$(level release:major release:minor)"
check "next: no tag is the floor" 0.1.0 "$(next patch 0.1.0 '' '')"
check "next: a released commit keeps its version" 0.1.0 "$(next major 0.1.0 v0.1.0 v0.1.0)"
check "next: patch" 0.1.1 "$(next patch 0.1.0 '' v0.1.0)"
check "next: minor" 0.2.0 "$(next minor 0.1.0 '' v0.1.0)"
check "next: major" 1.0.0 "$(next major 0.1.0 '' v0.1.0)"
check "next: a higher floor wins" 2.0.0 "$(next patch 2.0.0 '' v0.1.0)"
check "next: versions compare as numbers; other tags ignored" 0.10.1 \
  "$(next patch 0.1.0 v1 'v0.9.9 v0.10.0 v0.11.0-rc.1 v1 nightly')"
check "next: unknown level fails" failed "$(next huge 0.1.0 '' '')"
check "next: a floor that is not X.Y.Z fails" failed "$(next patch 1.0 '' '')"

printf '[workspace]\nversion = "9.9.9"\n\n[package]\nname = "x"\nversion = "1.2.3-dev"\n' > "$tmp/Cargo.toml"
check "floor: [package] version" 1.2.3 "$(floor "$tmp/Cargo.toml")"
printf '[workspace]\n\n[workspace.package]\nversion = "3.0.0"\n' > "$tmp/Cargo.toml"
check "floor: [workspace.package] version" 3.0.0 "$(floor "$tmp/Cargo.toml")"
check "floor: no file fails" failed "$(floor "$tmp/missing.toml")"

echo "publish and release plans"
publish() { sh "$root/publish/plan.sh" "$@" 2> /dev/null || echo failed; }
release() { sh "$root/release/plan.sh" "$@" 2> /dev/null || echo failed; }

check "publish: no release yet" create "$(publish none)"
check "publish: a draft is uploaded to and then published" "upload publish" "$(publish draft)"
check "publish: a re-run of a published release" upload "$(publish published)"
check "publish: unknown state fails" failed "$(publish '')"
check "release: first run" "create move" "$(release aaa '' none)"
check "release: tag made, release not" "create move" "$(release aaa aaa none)"
check "release: left as a draft" "publish move" "$(release aaa '' draft)"
check "release: only the major tag was left to move" move "$(release aaa aaa published)"
check "release: the version is on another commit" failed "$(release aaa bbb published)"
check "release: a tag elsewhere with no release" failed "$(release aaa bbb none)"

echo "$passes passed, $failures failed"
[ "$failures" -eq 0 ]
