# ADR-0001: One public repository holds the shared CI, callers use `@v1`, and it checks itself on GitHub's runners

- Status: accepted
- Date: 2026-12-07
- Mechanism: `.github/workflows/`, `.github/workflows/self-test.yml`, `release/release.sh` and
  `Makefile`.

## Context

The runner picker had been copied into ten repositories in six forms that had drifted apart. The
repositories belong to several organisations and a personal account.

## Decision

1. **One public repository, `knuth-me/ci`.** A private one is shared only within its own owner; an
   enterprise would still leave out the personal account. It holds no secrets, addresses or host
   names.
2. **Callers use `@v1`**, a tag moved by `make release`. A breaking change starts `v2`.
3. **It checks itself on GitHub's runners only.** No self-hosted runner is to be registered to it: a
   public repository's pull request could run code on that machine. The runner pool's repository
   must leave this one out of its list.

## Consequences

- Moving `v1` changes every caller's next run, so a change is tried from a caller by SHA first.
- `publish.yml` is not exercised by `self-test`, because running it makes a release.
- Nothing here enforces decision 3's exclusion; it lives where the runners are declared.
