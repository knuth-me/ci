#!/bin/sh
# Says which machine a job landed on, in the log and the job summary.
# In: LABELS (the job's runs-on value as JSON or text, may be empty), RUNNER_*, GITHUB_STEP_SUMMARY.
set -eu

labels=$(printf '%s' "${LABELS:-}" | tr -d '[]"\n' | sed 's/^ *//; s/, */,/g')
line="Running on ${RUNNER_NAME:-unknown} (${RUNNER_OS:-?}/${RUNNER_ARCH:-?}${labels:+, labels: $labels})"
echo "$line"
echo "$line" >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
