# ci

Shared GitHub Actions workflows and actions for the repositories of several owners. Public, because
that is what lets another owner call it; it holds no secrets, addresses or host names.

A whole job is a reusable workflow here. Steps inside the caller's own jobs are composite actions.

| Piece | Kind | Does |
|---|---|---|
| `.github/workflows/pick.yml` | workflow | Chooses where each platform's jobs run |
| `setup-rust` | action | Rust on GitHub, self-hosted Linux and the self-hosted Mac |
| `lint-tools` | action | taplo, hadolint, shellcheck, actionlint, gh, yamllint, jq |
| `runner-info` | action | Says which machine the job landed on |
| `.github/workflows/tag.yml` | workflow | Next `vX.Y.Z`, optionally tagged |
| `.github/workflows/publish.yml` | workflow | Checksums and a GitHub release |

Go and Node need nothing here: use `actions/setup-go` and `actions/setup-node`.

## Picker

```yaml
jobs:
  pick:
    uses: knuth-me/ci/.github/workflows/pick.yml@v1
    with:
      platforms: linux-x64
    secrets:
      runner-list-token: ${{ secrets.SELF_HOSTED_GH_ACTIONS_RUNNER_POOL }}

  lint:
    needs: pick
    name: lint (x64, ${{ needs.pick.outputs.where }})
    runs-on: ${{ fromJSON(needs.pick.outputs.runner) }}
    steps:
      - uses: actions/checkout@v7
      - run: make lint
```

Several platforms in one call, read from the `runners` map:

```yaml
    with:
      platforms: linux-x64 macos-arm64 windows-x64
      fallbacks: '{"macos-arm64":"macos-26"}'
# in a job:
    name: test (${{ fromJSON(needs.pick.outputs.runners)['macos-arm64'].tag }})   # test (arm64, arc-k3sm)
    runs-on: ${{ fromJSON(needs.pick.outputs.runners)['macos-arm64'].runs_on }}
```

Platforms: `linux-x64`, `linux-arm64`, `macos-arm64`, `macos-x64`, `windows-x64`, `windows-arm64`.
For each, in order:

1. `self-hosted`: an online runner labelled `self-hosted`, `homelab`, the OS and the architecture.
2. `arc`: for `linux-x64`, an online ARC runner (`runs-on: arc-k3s`).
3. `arc-k3sm`: for `macos-arm64`, an online ARC runner on k3sm (`runs-on: arc-k3sm-macos`).
4. `github-runner`: GitHub's runner, with a warning.

A busy self-hosted runner is waited for. An unknown platform or fallback key fails. No token warns
and uses GitHub's runners; a token that cannot list the runners fails. `pool-label`, `arc-label` and
`k3sm-label` replace the labels. `runner`, `where` and `available` describe the first platform.

An ARC runner takes one job, so while it is replaced a working pool can have none online. When
`linux-x64` or `macos-arm64` finds none, the list is read again every 5 seconds for up to 45 seconds
before GitHub's runner is chosen. A repository with no such pool waits those 45 seconds every time.

The check runs on the caller's own Linux runner (`arc-label`, `arc-k3s`), so it uses no GitHub-hosted
runner; a pull request from a fork is checked on `ubuntu-latest`. With the Linux pool down the check
itself queues, and GitHub cancels it after 24 hours: nothing falls back. It cannot run on the Mac
pool, whose runner does not resolve the `$/` the workflow uses.

## Setup actions

```yaml
      - uses: knuth-me/ci/setup-rust@v1
        with:
          components: clippy, rustfmt
          targets: x86_64-apple-darwin      # optional

      - uses: knuth-me/ci/lint-tools@v1
        with:
          tools: taplo hadolint shellcheck yamllint jq   # the default

      - uses: knuth-me/ci/runner-info@v1
        with:
          labels: ${{ needs.pick.outputs.runner }}
```

On a self-hosted Mac `setup-rust` puts Rust's directories in the job's temp directory, except in a
k3sm pod whose image brings `rustup`: there it uses the image's toolchain and leaves `CARGO_HOME` in
the pod's home, where a cache action can restore it.

## Versions and releases of a caller

```yaml
jobs:
  version:
    uses: knuth-me/ci/.github/workflows/tag.yml@v1
    permissions:
      contents: read        # write with push: true
      pull-requests: read
    with:
      floor-file: Cargo.toml   # or floor: 1.0.0; push: true to tag

  release:
    needs: [version, build]    # build uploads artifacts named pkg-*
    uses: knuth-me/ci/.github/workflows/publish.yml@v1
    permissions:
      contents: write
    with:
      version: ${{ needs.version.outputs.version }}
```

Both run on `ubuntu-latest` unless given `runs-on` (JSON) and `where`, from the picker's `runner` and
`where` outputs.

The version is the highest `vX.Y.Z` tag plus a patch, or a minor or major when the pull request is
labelled `release:minor` or `release:major`.

## What a calling repository needs

- The secret `SELF_HOSTED_GH_ACTIONS_RUNNER_POOL`: a token that may list its self-hosted runners.
  The job's built-in token cannot. Pass it by name; `secrets: inherit` does not cross owners.
- Self-hosted runners registered to it, among them a Linux ARC scale set labelled `arc-k3s`: the
  picker's check runs there, and without it the check queues until GitHub cancels it.
- An Actions policy that allows `knuth-me/ci`, where the owner restricts actions.

## Releasing this repository

Callers use `@v1`, so moving `v1` reaches all of them on their next run. Merging alone reaches
nobody: nothing moves `v1` but `make release` (`tag.yml` is what callers use for their own versions).

1. Merge the change; `self-test` passes on `main`.
2. Try the merge commit's SHA from a calling repository on the platforms the change touches
   (`@<sha>` in place of `@v1`).
3. `make release VERSION=1.x.y DRY_RUN=1`, then without `DRY_RUN`. It releases the head of `main` as
   `v1.x.y` and moves `v1` to it.

A breaking change is `v2.0.0`, which starts the `v2` tag and leaves `v1` where it is.

## Working on it

`make lint` (shellcheck, actionlint, yamllint) and `make test` (the picker against saved runner
lists in `tests/pick/`, and the version rules). `make pick-live REPO=owner/name` asks GitHub where
that repository's jobs would run now. Decisions are in `docs/decisions/`.
