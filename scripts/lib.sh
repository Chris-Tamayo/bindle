#!/bin/bash
# Shared helpers for scripts/fresh.sh and scripts/test.sh. macOS bash 3.2 safe.
set -euo pipefail

# Keep the Mac awake while a script runs (only that long): a sleeping Mac
# stalled builds and UI tests for minutes. Re-runs the calling script once
# under caffeinate, with the same arguments. -s matters: when the Mac is
# asleep and only up for a maintenance (dark) wake, -i alone doesn't stop it
# going back to sleep mid-run. -s holds it awake on AC power.
if [ -z "${BINDLE_CAFFEINATED:-}" ] && command -v caffeinate >/dev/null; then
  export BINDLE_CAFFEINATED=1
  exec caffeinate -i -s "$0" "$@"
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# One derived data folder per checkout, shared by fresh.sh and test.sh, so the
# test build reuses what the install build already compiled.
DD="${BINDLE_DERIVED_DATA:-$ROOT/build/dd}"
LOGS="$ROOT/build/logs"
mkdir -p "$LOGS"

# Both scripts build with the same settings. Any difference (coverage on/off,
# another architecture) would make xcodebuild recompile everything.
BUILD_FLAGS=(
  -project Bindle.xcodeproj
  -scheme Bindle
  -configuration Debug
  -derivedDataPath "$DD"
  ONLY_ACTIVE_ARCH=YES
  COMPILER_INDEX_STORE_ENABLE=NO
)
# The scheme gathers coverage, which would rebuild everything instrumented.
# xcodebuild only accepts -enableCodeCoverage on test actions, so add it there.
TEST_FLAGS=("${BUILD_FLAGS[@]}" -enableCodeCoverage NO)

now() { date +%s; }
step() { printf '\n==> %s\n' "$*"; }
elapsed() { echo "$(( $(now) - $1 ))s"; }

# Regenerate the Xcode project only when project.yml or the source tree changed.
generate_project() {
  if ! command -v xcodegen >/dev/null; then echo "xcodegen missing: brew install xcodegen" >&2; exit 1; fi
  if [ -d Bindle.xcodeproj ]; then xcodegen generate --use-cache --quiet; else xcodegen generate --quiet; fi
  # A symlinked xcodegen can't find its SettingPresets and writes a project
  # whose app is named ".app". Catch that here instead of in the build.
  if ! grep -q PRODUCT_NAME Bindle.xcodeproj/project.pbxproj; then
    echo "xcodegen made a project without its presets. Put xcodegen's real bin folder on PATH (don't symlink the binary), then: rm -rf Bindle.xcodeproj" >&2
    exit 1
  fi
}

# Prints the UDID of the available simulator with this exact name, or nothing.
sim_udid() {
  xcrun simctl list devices available -j | /usr/bin/python3 -c '
import json, sys
name = sys.argv[1]
for runtime, devices in json.load(sys.stdin)["devices"].items():
    for d in devices:
        if d["name"] == name and d.get("isAvailable", True):
            print(d["udid"]); sys.exit(0)
' "$1"
}

boot_sim() {
  xcrun simctl boot "$1" 2>/dev/null || true
  xcrun simctl bootstatus "$1" -b >/dev/null
}

# Runs xcodebuild quietly into a log; on failure prints the errors and the tail.
xcb() {
  local log="$1"; shift
  if ! xcodebuild "$@" >"$log" 2>&1; then
    grep -E 'error:|\*\* .* FAILED' "$log" | head -40 || true
    echo "--- last lines of $log ---"; tail -40 "$log"
    return 1
  fi
}
