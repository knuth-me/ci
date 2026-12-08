# ADR-0003: Setup steps are composite actions in shell, with no third-party setup action

- Status: accepted
- Date: 2026-12-07
- Mechanism: `setup-rust/`, `lint-tools/`, `runner-info/`, `tag/` and `publish/`.

## Context

The self-hosted Mac runs `github-act-runner`, not GitHub's runner, in a sandbox with no Homebrew, no
Rust, no sudo and a home shared between jobs. A called workflow's jobs reach self-hosted runners only
for the same owner.

## Decision

1. **Steps that run on our runners are composite actions** used inside the caller's own jobs, with
   their scripts beside them and `shell: bash` steps.
2. **`setup-rust` installs through `rustup` itself.** On a self-hosted Mac it keeps everything Rust
   writes in the job's temp directory.
3. **`lint-tools` installs into the job's temp directory**, so it needs no sudo for the released
   tools.
4. **No Go or Node wrapper:** GitHub's own setup actions do it.
5. **No shared lint, build or test workflow:** those jobs stay in each repository.

## Consequences

- `setup-rust` on the self-hosted Mac, and any of these actions under `github-act-runner`, are not
  exercised by `self-test`; a caller that uses that runner is where they are first proven.
- `lint-tools` does not run on Windows.
