#!/bin/sh
# What publishing does for the state a release is already in: none, draft or published. A draft is
# what a cancelled upload leaves behind, and uploading to it again would not publish it.
set -eu

case "${1:-}" in
  none) echo create ;;
  draft) echo "upload publish" ;;
  published) echo upload ;;
  *)
    echo "plan.sh: unknown release state '${1:-}'" >&2
    exit 1
    ;;
esac
