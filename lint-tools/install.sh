#!/bin/sh
# Installs lint tools for one job. The release tools go in the job's temp directory (no sudo) and
# come first on PATH, so a runner's older copy is not used. yamllint and jq are used where present
# and installed with apt where not; without apt, yamllint comes from pip.
#
# In: TOOLS, TAPLO_VERSION, HADOLINT_VERSION, SHELLCHECK_VERSION, ACTIONLINT_VERSION, GH_VERSION,
#     RUNNER_OS, RUNNER_ARCH, RUNNER_TEMP, GITHUB_PATH.
set -euf

fail() {
  echo "::error::$*"
  exit 1
}
as_root() {
  if [ "$(id -u)" = 0 ]; then "$@"; else sudo -n "$@"; fi
}

: "${RUNNER_TEMP:?not set}" "${GITHUB_PATH:?not set}"

# Each project names its OS and processor its own way. github-act-runner (the self-hosted Mac) gives
# RUNNER_ARCH in lower case, GitHub's runner in upper case.
case "$RUNNER_OS/$(printf '%s' "$RUNNER_ARCH" | tr '[:lower:]' '[:upper:]')" in
  Linux/X64) taplo=linux-x86_64 hadolint=linux-x86_64 shellcheck=linux.x86_64 actionlint=linux_amd64 gh=linux_amd64.tar.gz ;;
  Linux/ARM64) taplo=linux-aarch64 hadolint=linux-arm64 shellcheck=linux.aarch64 actionlint=linux_arm64 gh=linux_arm64.tar.gz ;;
  macOS/ARM64) taplo=darwin-aarch64 hadolint=macos-arm64 shellcheck=darwin.aarch64 actionlint=darwin_arm64 gh=macOS_arm64.zip ;;
  macOS/X64) taplo=darwin-x86_64 hadolint=macos-x86_64 shellcheck=darwin.x86_64 actionlint=darwin_amd64 gh=macOS_amd64.zip ;;
  *) fail "lint-tools runs on Linux and macOS, not $RUNNER_OS/$RUNNER_ARCH" ;;
esac

bin="$RUNNER_TEMP/lint-tools/bin"
work="$RUNNER_TEMP/lint-tools/work"
mkdir -p "$bin" "$work"
echo "$bin" >> "$GITHUB_PATH"

fetch() { # <url> <file>
  curl --proto '=https' --tlsv1.2 --retry 5 --retry-connrefused -fsSL -o "$2" "$1"
}

for tool in $(printf '%s' "$TOOLS" | tr ',\n' '  '); do
  case "$tool" in
    taplo)
      fetch "https://github.com/tamasfe/taplo/releases/download/$TAPLO_VERSION/taplo-$taplo.gz" "$work/taplo.gz"
      gunzip -f "$work/taplo.gz"
      install -m 0755 "$work/taplo" "$bin/taplo"
      "$bin/taplo" --version
      ;;
    hadolint)
      fetch "https://github.com/hadolint/hadolint/releases/download/v$HADOLINT_VERSION/hadolint-$hadolint" "$work/hadolint"
      install -m 0755 "$work/hadolint" "$bin/hadolint"
      "$bin/hadolint" --version
      ;;
    shellcheck)
      fetch "https://github.com/koalaman/shellcheck/releases/download/v$SHELLCHECK_VERSION/shellcheck-v$SHELLCHECK_VERSION.$shellcheck.tar.xz" "$work/shellcheck.tar.xz"
      tar -xJf "$work/shellcheck.tar.xz" -C "$work"
      install -m 0755 "$work/shellcheck-v$SHELLCHECK_VERSION/shellcheck" "$bin/shellcheck"
      "$bin/shellcheck" --version
      ;;
    actionlint)
      fetch "https://github.com/rhysd/actionlint/releases/download/v$ACTIONLINT_VERSION/actionlint_${ACTIONLINT_VERSION}_$actionlint.tar.gz" "$work/actionlint.tar.gz"
      tar -xzf "$work/actionlint.tar.gz" -C "$work" actionlint
      install -m 0755 "$work/actionlint" "$bin/actionlint"
      "$bin/actionlint" -version
      ;;
    gh)
      archive="gh_${GH_VERSION}_$gh"
      fetch "https://github.com/cli/cli/releases/download/v$GH_VERSION/$archive" "$work/$archive"
      case "$archive" in
        *.zip) unzip -q -o "$work/$archive" -d "$work" ;;
        *) tar -xzf "$work/$archive" -C "$work" ;;
      esac
      archive=${archive%.zip}
      install -m 0755 "$work/${archive%.tar.gz}/bin/gh" "$bin/gh"
      "$bin/gh" --version
      ;;
    yamllint | jq)
      # A Mac has no apt, so there yamllint comes from pip, in a venv that leaves with the job.
      if [ "$tool" = yamllint ] && ! command -v yamllint > /dev/null 2>&1 && ! command -v apt-get > /dev/null 2>&1; then
        command -v python3 > /dev/null 2>&1 || fail "yamllint needs apt or python3 on this runner"
        venv="$RUNNER_TEMP/lint-tools/venv"
        python3 -m venv "$venv"
        "$venv/bin/pip" install --quiet --no-cache-dir --disable-pip-version-check yamllint
        ln -sf "$venv/bin/yamllint" "$bin/yamllint"
        "$bin/yamllint" --version
        continue
      fi
      if ! command -v "$tool" > /dev/null 2>&1; then
        command -v apt-get > /dev/null 2>&1 || fail "$tool is not on this runner and there is no apt to install it with"
        as_root apt-get update
        as_root apt-get install -y --no-install-recommends "$tool"
      fi
      "$tool" --version
      ;;
    *) fail "unknown tool '$tool' (taplo, hadolint, shellcheck, actionlint, gh, yamllint, jq)" ;;
  esac
done
