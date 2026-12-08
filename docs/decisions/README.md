# Decision log

One decision per record, `NNNN-short-title.md`. Append-only: an accepted record is never edited or
deleted, only superseded by a new one that links to it. A record ships in the same pull request as
what implements it, and names those paths on its `- Mechanism:` line.

| # | Title | Status |
|---|---|---|
| [0001](0001-one-public-repository-called-at-v1.md) | One public repository holds the shared CI, callers use `@v1`, and it checks itself with its own picker | accepted |
| [0002](0002-the-picker-is-a-reusable-workflow-over-shell-and-jq.md) | The picker is a reusable workflow over shell and jq, one call for every platform | accepted |
| [0003](0003-setup-steps-are-composite-actions-in-shell.md) | Setup steps are composite actions in shell, with no third-party setup action | accepted |
| [0004](0004-the-picker-runs-on-the-callers-runner-and-uses-githubs-only-when-asked.md) | The picker runs on the caller's own runner and uses GitHub's only when asked | accepted |
