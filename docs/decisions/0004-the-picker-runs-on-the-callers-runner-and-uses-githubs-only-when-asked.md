# ADR-0004: The picker runs on the caller's own runner and uses GitHub's only when asked

- Status: accepted
- Date: 2026-12-08
- Mechanism: `.github/workflows/pick.yml`, `pick/` and `tests/pick/`.
- Supersedes parts of [ADR-0002](0002-the-picker-is-a-reusable-workflow-over-shell-and-jq.md):
  decision 6 ("a job always ends on a runner") and the last sentence of decision 7 (no token uses
  GitHub's runners).

## Context

The check ran on `ubuntu-latest`. It cost GitHub minutes, and when a caller's account had used its
allowance the check never started, so no job of the run did.

## Decision

1. **The check runs on the caller's Linux runner**, `arc-k3s` by default. It installs `gh` where the
   image has none.
2. **A self-hosted runner that is busy or offline is queued for**, and so is one that is not listed:
   `linux-x64` and `macos-arm64` queue for their scale set's label, with a warning naming the setting
   that changes it. An ARC runner takes one job, so a platform with a working pool can have none
   listed for a moment. Without a token those two fail. Platforms the homelab has no pool for still
   go to GitHub's runners.
3. **One opt-in puts a caller back on GitHub:** the input `github-runners` or the caller's variable
   `CI_GITHUB_RUNNERS`.
4. **A pull request from a fork counts as opted in**, so the default never puts a fork's code on a
   self-hosted runner.

## Consequences

- A repository with no Linux scale set queues at the check until it sets the variable. GitHub
  cancels a queued job after 24 hours.
- There is no automatic fallback when the Linux pool is down, and the check cannot run on the Mac
  pool: its runner (github-act-runner) does not resolve `$/`.
- The check takes one slot of the caller's Linux scale set for a short while, and waits for one
  when all are busy, also before macOS jobs are placed.
- A repository that asks for `linux-x64` or `macos-arm64` without that scale set does not fail: the
  job waits until GitHub cancels it, and only the check's warning says why.
