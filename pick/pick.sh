#!/bin/sh
# Chooses a runner for every platform asked for: a self-hosted one, and GitHub's only where
# ALLOW_HOSTED=true or the homelab has no pool for the platform. The rules are pick.jq; this reads
# the settings and the runner list and writes outputs.
#
# In:  PLATFORMS (<os>-<arch> separated by spaces, commas or newlines), FALLBACKS (JSON object,
#      platform -> runs-on value), POOL_LABEL, ARC_LABEL, K3SM_LABEL, ALLOW_HOSTED (true or
#      anything else), RUNNER_NAME, GH_TOKEN (may list the repository's runners),
#      GITHUB_REPOSITORY, GITHUB_OUTPUT, GITHUB_STEP_SUMMARY.
#      RUNNERS_FILE: a saved API answer, read instead of calling the API (tests).
# Out: runners (JSON map), and runner, where and available for the first platform.
set -euf

fail() {
  echo "::error::$*"
  exit 1
}

command -v jq > /dev/null 2>&1 || fail "jq is not installed on this runner"
: "${GITHUB_OUTPUT:?not set}" "${GITHUB_REPOSITORY:?not set}"
summary=${GITHUB_STEP_SUMMARY:-/dev/null}
rules="$(dirname "$0")/pick.jq"

defaults='{"linux-x64":"ubuntu-latest","linux-arm64":"ubuntu-24.04-arm",
  "macos-arm64":"macos-latest","macos-x64":"macos-15-intel",
  "windows-x64":"windows-latest","windows-arm64":"windows-11-arm"}'

fallbacks=$defaults
if [ -n "${FALLBACKS:-}" ]; then
  # shellcheck disable=SC2016  # $given and $d are jq variables, not shell ones.
  fallbacks=$(jq -cn --argjson d "$defaults" --argjson given "$FALLBACKS" '
    if ($given | type) == "object"
       and (($given | keys) - ($d | keys) | length) == 0
       and all($given[]; type == "string" or (type == "array" and length > 0 and all(.[]; type == "string")))
    then $d + $given else error("invalid") end' 2> /dev/null) ||
    fail "fallbacks must be a JSON object from platform ($(jq -rn --argjson d "$defaults" '$d | keys_unsorted | join(", ")')) to a runner label or a list of labels, got: $FALLBACKS"
fi

# An unknown platform fails: read as "anything" or "nothing" it would send the job somewhere nobody
# asked for. All are checked before anything is written.
platforms=$(printf '%s' "${PLATFORMS:-linux-x64}" | tr ',\n' '  ')
first=
for platform in $platforms; do
  # shellcheck disable=SC2016  # $d and $p are jq variables, not shell ones.
  jq -en --argjson d "$defaults" --arg p "$platform" '$d | has($p)' > /dev/null ||
    fail "unknown platform '$platform'. Use linux-x64, linux-arm64, macos-arm64, macos-x64, windows-x64 or windows-arm64."
  first=${first:-$platform}
done
[ -n "$first" ] || fail "no platform was asked for"

hosted=false
[ "${ALLOW_HOSTED:-}" != true ] || hosted=true
way_out="To use GitHub's runners instead, set the repository variable CI_GITHUB_RUNNERS to true (or the input github-runners) and run all jobs again."

# No token: the list is read as empty. A token that cannot list the runners: fail.
can_list=false
[ -z "${GH_TOKEN:-}" ] || can_list=true
runners='[]'
reason="no matching self-hosted runner is online"
if [ -n "${GH_TOKEN:-}" ]; then
  list=${RUNNERS_FILE:-}
  if [ -z "$list" ]; then
    list=$(mktemp "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/runners.XXXXXX")
    trap 'rm -f "$list"' EXIT
    # Pages are written one after the other; `jq -s` reads them all.
    gh api "repos/$GITHUB_REPOSITORY/actions/runners?per_page=100" --paginate > "$list" ||
      fail "the runner list could not be read. Check that the runner-list token is valid and may list this repository's self-hosted runners."
  fi
  runners=$(jq -cs 'if length == 0 or any(.[]; (.runners | type) != "array") then error("no list")
    else [.[].runners[]] end' "$list" 2> /dev/null) ||
    fail "the runner list could not be read. Check that the runner-list token is valid and may list this repository's self-hosted runners."
else
  reason="no runner-list token was given"
  echo "::warning::no runner-list token was given, so self-hosted runners cannot be listed."
fi

picks='{}'
for platform in $platforms; do
  # shellcheck disable=SC2016  # $f and $p are jq variables, not shell ones.
  fallback=$(jq -cn --argjson f "$fallbacks" --arg p "$platform" '$f[$p]')
  pick=$(printf '%s' "$runners" | jq -c --arg platform "$platform" --arg pool "${POOL_LABEL:-homelab}" \
    --arg arc "${ARC_LABEL:-arc-k3s}" --arg k3sm "${K3SM_LABEL:-arc-k3sm-macos}" \
    --argjson fallback "$fallback" --argjson hosted "$hosted" --argjson can_list "$can_list" \
    --arg self "${RUNNER_NAME:-}" -f "$rules")
  labels=$(printf '%s' "$pick" | jq -r '.runs_on | if type == "array" then join(",") else . end')
  where=$(printf '%s' "$pick" | jq -r .where)
  online=$(printf '%s' "$pick" | jq -r .online)
  idle=$(printf '%s' "$pick" | jq -r .idle)
  registered=$(printf '%s' "$pick" | jq -r .registered)

  if [ "$where" = none ]; then
    fail "$platform: $reason. $way_out"
  elif [ "$where" = github-runner ]; then
    echo "::warning::$platform: $reason. Falling back to the GitHub-hosted runner $labels; its minutes are billed on private repositories."
    detail=github-runner
  else
    if [ "$registered" -eq 0 ]; then
      echo "::warning::$platform: no matching self-hosted runner is listed for this repository. The job queues for the label $labels, which a runner being replaced picks up in a moment. If this repository has no such scale set, the job waits until GitHub cancels it after 24 hours. $way_out"
    elif [ "$online" -eq 0 ]; then
      echo "::warning::$platform: the matching self-hosted runner(s) are registered but offline. The job queues until one is back; GitHub cancels it after 24 hours. $way_out"
    elif [ "$idle" -eq 0 ]; then
      echo "::notice::$platform: $online matching runner(s) online, all busy. The job queues for one; it does not move to a GitHub-hosted runner."
    fi
    detail="$where, $online online, $idle idle"
  fi
  echo "Selected runner for $platform: $labels ($detail)"
  echo "Selected runner for $platform: \`$labels\` ($detail)" >> "$summary"

  # shellcheck disable=SC2016  # $p and $pick are jq variables, not shell ones.
  picks=$(printf '%s' "$picks" | jq -c --arg p "$platform" --argjson pick "$pick" \
    '. + {($p): ($pick | {runs_on, where, tag, available})}')
done

{
  echo "runners=$picks"
  # shellcheck disable=SC2016  # $p is a jq variable, not a shell one.
  printf '%s' "$picks" | jq -r --arg p "$first" \
    '.[$p] | "runner=\(.runs_on | tojson)", "where=\(.where)", "available=\(.available)"'
} >> "$GITHUB_OUTPUT"
