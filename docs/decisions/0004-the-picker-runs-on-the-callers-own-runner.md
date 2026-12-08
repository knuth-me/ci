# ADR-0004: The picker runs on the caller's own runner

- Status: accepted
- Date: 2026-12-08
- Mechanism: `.github/workflows/pick.yml`, `pick/` and `tests/pick/`.
- Supersedes part of [ADR-0002](0002-the-picker-is-a-reusable-workflow-over-shell-and-jq.md):
  decision 6's "a job always ends on a runner", which no longer holds for the check itself.

## Context

The check ran on `ubuntu-latest`. It cost GitHub minutes, and when a caller's account had used its
allowance the check never started, so no job of the run did.

## Decision

1. **The check runs on the caller's Linux runner**, `arc-k3s` by default. It installs `gh` where the
   image has none. A pull request from a fork is checked on `ubuntu-latest`, as before.
2. **The picking rules do not change**, and there is no setting for them: a busy self-hosted runner is
   queued for, and GitHub's runner is used when none is online or no token was given.
3. **An empty answer is asked again.** An ARC runner takes one job, so a working pool can have none
   online while one is replaced. For `linux-x64` and `macos-arm64` the list is read every 5 seconds
   for up to 45 seconds before GitHub's runner is chosen.

## Consequences

- With the Linux pool down the check queues and nothing falls back; GitHub cancels it after 24 hours.
  The check cannot run on the Mac pool, whose runner (github-act-runner) does not resolve `$/`.
- A repository with no Linux scale set cannot use the picker: its check never starts.
- A pool that is down, or one a repository does not have, delays the pick by 45 seconds.
- A replacement that takes longer than 45 seconds still goes to GitHub's runner.
- The check takes one slot of the caller's Linux scale set, and waits for one when all are busy.
