#!/bin/bash
# Lint, build for testing, unit tests, then UI tests spread over parallel
# simulator clones. Never touches the "MyBinder Fresh" simulator.
# Run it AFTER scripts/fresh.sh (it reuses that build). See CLAUDE.md.
#
#   scripts/test.sh                       # lint + unit + all UI tests
#   scripts/test.sh unit                  # lint + unit tests only
#   scripts/test.sh ui SearchUITests ...  # only these UI test classes
#
# Env: TEST_SIM (simulator name, default iPhone 18 Pro), UI_WORKERS (parallel
# UI test simulators, default from the Mac's performance cores).
source "$(dirname "$0")/lib.sh"

MODE="${1:-all}"; [ $# -gt 0 ] && shift
START=$(now)
SUMMARY=""
note() { SUMMARY="$SUMMARY\n$*"; }

TEST_SIM="${TEST_SIM:-iPhone 18 Pro}"
UDID=$(sim_udid "$TEST_SIM")
if [ -z "$UDID" ]; then
  echo "No simulator named \"$TEST_SIM\". Set TEST_SIM to one from: xcrun simctl list devices available" >&2
  exit 1
fi
( boot_sim "$UDID" ) & BOOT_PID=$!

if [ -z "${UI_WORKERS:-}" ]; then
  CORES=$(sysctl -n hw.perflevel0.physicalcpu 2>/dev/null || sysctl -n hw.physicalcpu)
  UI_WORKERS=$(( CORES / 2 )); [ "$UI_WORKERS" -lt 2 ] && UI_WORKERS=2; [ "$UI_WORKERS" -gt 4 ] && UI_WORKERS=4
fi

if command -v swiftlint >/dev/null; then
  step "SwiftLint"
  T=$(now); swiftlint --strict --quiet; note "lint       ok   $(elapsed "$T")"
fi

step "Generate project"
generate_project

step "Build for testing"
T=$(now)
xcb "$LOGS/test-build.log" build-for-testing "${BUILD_FLAGS[@]}" -destination "id=$UDID"
note "build      ok   $(elapsed "$T")"
wait "$BOOT_PID"

RESULTS="$ROOT/build/results"; mkdir -p "$RESULTS"
FAILED=0

# run_tests <label> <log> <xcodebuild test args...>
run_tests() {
  local label="$1" log="$2"; shift 2
  local bundle="$RESULTS/$label-$(date +%H%M%S).xcresult"
  local T; T=$(now)
  set +e
  xcodebuild test-without-building "${BUILD_FLAGS[@]}" -destination "id=$UDID" \
    -resultBundlePath "$bundle" "$@" >"$log" 2>&1
  local rc=$?
  set -e
  local counts
  counts=$(grep -E "Executed [0-9]+ tests?" "$log" | tail -1 | sed -E 's/.*(Executed [0-9]+ tests?, with [0-9]+ failures?).*/\1/')
  if [ $rc -ne 0 ]; then
    FAILED=1
    note "$(printf '%-10s FAIL %s  %s' "$label" "$(elapsed "$T")" "$counts")"
    grep -E "error: |Test Case .* failed|\*\* TEST .* FAILED" "$log" | head -30 || true
    echo "full log: $log"
  else
    note "$(printf '%-10s ok   %s  %s' "$label" "$(elapsed "$T")" "$counts")"
  fi
  # Flaky: failed once, then passed on the retry.
  grep -oE "Test Case '-\[[A-Za-z.]+ [A-Za-z0-9_]+\]' failed" "$log" | sort -u | while read -r line; do
    name=$(echo "$line" | sed -E "s/Test Case '-\[(.*)\]' failed/\1/")
    grep -q "Test Case '-\[$name\]' passed" "$log" && echo "FLAKY: $name failed, then passed on retry"
  done || true
  slowest "$bundle"
}

# The five slowest tests in a result bundle, so slow tests get noticed.
slowest() {
  xcrun xcresulttool get test-results tests --path "$1" 2>/dev/null | /usr/bin/python3 -c '
import json, sys
try: data = json.load(sys.stdin)
except Exception: sys.exit(0)
out = []
def walk(n):
    if n.get("nodeType") == "Test Case" and "durationInSeconds" in n:
        out.append((n["durationInSeconds"], n.get("nodeIdentifier") or n["name"]))
    for c in n.get("children", []): walk(c)
for n in data.get("testNodes", []): walk(n)
if out:
    print("slowest:")
    for d, name in sorted(out, reverse=True)[:5]: print(f"  {d:6.1f}s  {name}")
' || true
}

if [ "$MODE" = "all" ] || [ "$MODE" = "unit" ]; then
  step "Unit tests"
  run_tests unit "$LOGS/unit.log" -only-testing:BindleTests -parallel-testing-enabled NO
fi

if [ "$MODE" = "all" ] || [ "$MODE" = "ui" ]; then
  ONLY=(-only-testing:BindleUITests)
  if [ $# -gt 0 ]; then ONLY=(); for c in "$@"; do ONLY+=("-only-testing:BindleUITests/$c"); done; fi
  step "UI tests on $UI_WORKERS parallel simulators"
  run_tests ui "$LOGS/ui.log" "${ONLY[@]}" \
    -parallel-testing-enabled YES -parallel-testing-worker-count "$UI_WORKERS" \
    -retry-tests-on-failure -test-iterations 2
fi

printf "\n==> Summary ($(git rev-parse --short HEAD), $(elapsed "$START") total)$SUMMARY\n"
exit $FAILED
