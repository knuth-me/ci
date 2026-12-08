# ADR-0001: One public repository holds the shared CI, callers use `@v1`, and it checks itself with its own picker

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
3. **It checks itself with its own picker**, on the self-hosted Linux and Mac runners registered to
   it when they are online, and on GitHub's otherwise.

## Consequences

- Moving `v1` changes every caller's next run, so a change is tried from a caller by SHA first.
- `publish.yml` is not exercised by `self-test`, because running it makes a release.
- A pull request from a fork gets no secret, so the picker sends it to GitHub's runners. The fork can
  still rewrite a workflow to name a self-hosted label; GitHub's approval setting for fork pull
  requests is what stands between that and the runners.
