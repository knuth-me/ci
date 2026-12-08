# ADR-0002: The picker is a reusable workflow over shell and jq, one call for every platform

- Status: accepted
- Date: 2026-12-07
- Mechanism: `.github/workflows/pick.yml`, `pick/` and `tests/`.

## Decision

1. **A reusable workflow, with its logic in an action beside it** (`uses: $/pick`). `runs-on` is
   fixed before a job starts, so picking is a job of its own; an action alone would make every
   caller write that job. The logic in a script can be tested against saved runner lists.
2. **Shell and jq**, so the pick job needs no checkout and no toolchain.
3. **One call picks every platform** and returns a map; `runner`, `where` and `available` repeat the
   first platform for a caller with one.
4. **Online decides, not busy.** A busy self-hosted runner is queued for, never swapped for a paid
   one.
5. **ARC runners are matched by their scale set's label or by name**, because GitHub lists them with
   no labels today. `runs-on` is the scale set's label.
6. **No switch forbids the paid fallback.** A job always ends on a runner.
7. **Mistakes are loud:** an unknown platform or fallback key fails, and so does a token that cannot
   list the runners. No token at all warns and uses GitHub's runners.

## Consequences

- A job queued more than 24 hours for a self-hosted runner is cancelled by GitHub.
- A scale set that scales to zero registers no runner and is not found: each keeps one registered.
- A pick with no architecture ("either") is no longer possible; a platform names both.
