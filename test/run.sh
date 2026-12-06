#!/bin/bash
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
arena="${SIGNALBOX_BUILD_PATH:-$HOME/BuildDrive/scratch/signalbox-core/$(basename "$repo")}"
lease="$HOME/.claude/scripts/build-lease.sh"
mode="${1:-test}"
if [ "$#" -gt 0 ]; then shift; fi
case "$mode" in
  test)
    exec "$lease" --reason verify --label signalbox-core-tests -- /bin/bash -c '
      set -euo pipefail
      repo=$1; arena=$2; shift 2
      swift test --package-path "$repo" --scratch-path "$arena" "$@"
      bin_path=$(swift build --package-path "$repo" --scratch-path "$arena" --show-bin-path)
      python3 "$repo/test/fixture-command.test.py" "$bin_path/signalbox-fixture" "$repo" "$arena"
    ' bash "$repo" "$arena" "$@"
    ;;
  fixture)
    # Keep admission/build diagnostics on stderr and reserve stdout for JSON.
    exec "$lease" --reason verify --label signalbox-core-fixture -- /bin/bash -c '
      set -euo pipefail
      repo=$1; arena=$2; shift 2
      exec swift run --package-path "$repo" --scratch-path "$arena" signalbox-fixture "$@" 1>&3 3>&-
    ' bash "$repo" "$arena" "$@" 3>&1 1>&2
    ;;
  *)
    echo 'usage: test/run.sh [test [swift-test-options] | fixture <fixture.json> --now-nanoseconds <uint64>]' >&2
    exit 64
    ;;
esac
