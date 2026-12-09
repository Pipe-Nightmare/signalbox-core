#!/bin/bash
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
lease="$HOME/.claude/scripts/build-lease.sh"

# The maintainer's machines queue every build through a private lease script and keep
# build output on a separate drive. Anywhere else (contributors, GitHub Actions) the
# same commands run directly, with build output in the package's own .build folder.
if [ -x "$lease" ]; then
  default_arena="$HOME/BuildDrive/scratch/signalbox-core/$(basename "$repo")"
else
  default_arena="$repo/.build"
fi
arena="${SIGNALBOX_BUILD_PATH:-$default_arena}"

run() { # run <label> <command...>
  local label=$1; shift
  if [ -x "$lease" ]; then
    exec "$lease" --reason verify --label "$label" -- "$@"
  fi
  exec "$@"
}

mode="${1:-test}"
if [ "$#" -gt 0 ]; then shift; fi
case "$mode" in
  test)
    run signalbox-core-tests /bin/bash -c '
      set -euo pipefail
      repo=$1; arena=$2; shift 2
      swift test --package-path "$repo" --scratch-path "$arena" "$@"
      bin_path=$(swift build --package-path "$repo" --scratch-path "$arena" --show-bin-path)
      python3 "$repo/test/fixture-command.test.py" "$bin_path/signalbox-fixture" "$repo" "$arena"
    ' bash "$repo" "$arena" "$@"
    ;;
  fixture)
    # Keep admission/build diagnostics on stderr and reserve stdout for JSON.
    run signalbox-core-fixture /bin/bash -c '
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
