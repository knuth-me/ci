#!/bin/sh
# Rust for one job, on GitHub's runners, the self-hosted Linux images and the self-hosted Mac.
#
# In: TOOLCHAIN, COMPONENTS, TARGETS, INSTALL_CC, RUNNER_OS, RUNNER_ENVIRONMENT, RUNNER_TEMP,
#     GITHUB_ENV, GITHUB_PATH.
set -eu

fail() {
  echo "::error::$*"
  exit 1
}
as_root() {
  if [ "$(id -u)" = 0 ]; then "$@"; else sudo -n "$@"; fi
}

: "${RUNNER_TEMP:?not set}" "${GITHUB_ENV:?not set}" "${GITHUB_PATH:?not set}"
isolated=false

# A self-hosted Mac is not a GitHub image: no sudo, and usually no Rust and a home shared with every
# other job, so everything Rust writes goes in the job's temp directory, which leaves with the job.
# The exception is a one-job k3sm pod (its image sets K3SM_ROOTFS) that brings rustup with it: its
# home is its own, and what a cache action restores must be under that home, not the temp directory.
if [ "$RUNNER_OS" = macOS ] && [ "${RUNNER_ENVIRONMENT:-}" != github-hosted ]; then
  missing=
  for tool in git curl tar shasum cc clang ld ar lipo codesign xcrun python3 hdiutil plutil; do
    command -v "$tool" > /dev/null 2>&1 || missing="$missing $tool"
  done
  # git, clang and python3 are stubs that exist without the Command Line Tools and then fail.
  for tool in git clang python3; do
    if command -v "$tool" > /dev/null 2>&1 && ! "$tool" --version > /dev/null 2>&1; then
      missing="$missing $tool(stub)"
    fi
  done
  [ -z "$missing" ] || fail "this Mac runner lacks:$missing. Install the Command Line Tools on the runner host (xcode-select --install)."
  xcrun --show-sdk-path > /dev/null 2>&1 || fail "xcrun finds no macOS SDK. Install the Command Line Tools on the runner host."
  if [ -z "${K3SM_ROOTFS:-}" ] || ! command -v rustup > /dev/null 2>&1; then isolated=true; fi
fi

if [ "$isolated" = true ]; then
  CARGO_HOME="$RUNNER_TEMP/cargo"
  RUSTUP_HOME="$RUNNER_TEMP/rustup"
  TMPDIR="$RUNNER_TEMP/tmp"
  mkdir -p "$CARGO_HOME" "$RUSTUP_HOME" "$TMPDIR"
  {
    echo "CARGO_HOME=$CARGO_HOME"
    echo "RUSTUP_HOME=$RUSTUP_HOME"
    echo "TMPDIR=$TMPDIR"
  } >> "$GITHUB_ENV"
  export CARGO_HOME RUSTUP_HOME TMPDIR
  if [ -z "${HOME:-}" ] || [ ! -w "${HOME:-/nonexistent}" ]; then
    HOME="$RUNNER_TEMP/home"
    mkdir -p "$HOME"
    echo "HOME=$HOME" >> "$GITHUB_ENV"
    export HOME
  fi
fi

# Rust links with the system's C compiler, which the self-hosted Linux image does not have.
if [ "$RUNNER_OS" = Linux ] && [ "${INSTALL_CC:-true}" = true ] && ! command -v cc > /dev/null 2>&1; then
  as_root apt-get update
  as_root apt-get install -y --no-install-recommends gcc libc6-dev
fi

# rustup, only where the runner has none (an isolated Mac always installs its own).
if [ "$isolated" = true ] || ! command -v rustup > /dev/null 2>&1; then
  command -v curl > /dev/null 2>&1 || fail "curl is needed to install rustup"
  curl --proto '=https' --tlsv1.2 --retry 5 --retry-connrefused --location --silent --show-error \
    --fail --output "$RUNNER_TEMP/rustup-init.sh" https://sh.rustup.rs
  sh "$RUNNER_TEMP/rustup-init.sh" -y --no-modify-path --default-toolchain none --profile minimal
  bin="${CARGO_HOME:-$HOME/.cargo}/bin"
  PATH="$bin:$PATH"
  export PATH
  if command -v cygpath > /dev/null 2>&1; then cygpath -w "$bin" >> "$GITHUB_PATH"; else echo "$bin" >> "$GITHUB_PATH"; fi
fi

toolchain=${TOOLCHAIN:-stable}
# As dtolnay/rust-toolchain does: lets rustup replace a component where a rename cannot cross
# overlayfs layers, as in a container image that already has a toolchain.
export RUSTUP_PERMIT_COPY_RENAME=1
set -f
set -- toolchain install "$toolchain" --profile minimal --no-self-update
for component in $(printf '%s' "${COMPONENTS:-}" | tr ',' ' '); do set -- "$@" --component "$component"; done
for target in $(printf '%s' "${TARGETS:-}" | tr ',' ' '); do set -- "$@" --target "$target"; done
rustup "$@"
rustup default "$toolchain"

[ -n "${CARGO_TERM_COLOR:-}" ] || echo "CARGO_TERM_COLOR=always" >> "$GITHUB_ENV"
[ -n "${CARGO_INCREMENTAL:-}" ] || echo "CARGO_INCREMENTAL=0" >> "$GITHUB_ENV"

rustup run "$toolchain" rustc --version
rustup run "$toolchain" cargo --version
