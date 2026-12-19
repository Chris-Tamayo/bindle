#!/bin/bash
# Lint, build for testing, unit tests, then UI tests spread over parallel
# simulator clones. Never touches the "MyBinder Fresh" simulator.
# Run it AFTER scripts/fresh.sh (it reuses that build). See CLAUDE.md.
#
# UI TESTS ARE PAUSED UNTIL LAUNCH (Chris, Dec 2026): a plain run is lint +
# unit tests. RUN_UI_TESTS=1 brings the UI tests back into a plain run; to
# bring them back for good, change the RUN_UI_TESTS default below to 1.
#
#   scripts/test.sh                       # lint + unit (+ all UI tests if RUN_UI_TESTS=1)
#   scripts/test.sh unit                  # lint + unit tests only
#   scripts/test.sh ui SearchUITests ...  # only these UI test classes (always runs them)
#
# Env: TEST_SIM (simulator name, default "Bindle Test (<checkout folder>)",
# created from TEST_DEVICE_TYPE, default iPhone 18 Pro, if missing),
# UI_WORKERS (parallel UI test simulators, default from the performance cores).
source "$(dirname "$0")/lib.sh"

MODE="${1:-all}"; [ $# -gt 0 ] && shift
RUN_UI_TESTS="${RUN_UI_TESTS:-0}"
START=$(now)
SUMMARY=""
FAILED=0
note() { SUMMARY="$SUMMARY\n$*"; }

# Each checkout tests on its own simulator, so two sessions testing at once
# don't install over each other's test runner (that kills it mid-run).
TEST_SIM="${TEST_SIM:-Bindle Test ($(basename "$ROOT"))}"
UDID=$(sim_udid "$TEST_SIM")
if [ -z "$UDID" ]; then
  step "Create simulator \"$TEST_SIM\" (once per checkout)"
  UDID=$(xcrun simctl create "$TEST_SIM" "${TEST_DEVICE_TYPE:-iPhone 18 Pro}")
fi
( boot_sim "$UDID" ) & BOOT_PID=$!

if [ -z "${UI_WORKERS:-}" ]; then
  CORES=$(sysctl -n hw.perflevel0.physicalcpu 2>/dev/null || sysctl -n hw.physicalcpu)
  UI_WORKERS=$(( CORES / 2 )); [ "$UI_WORKERS" -lt 2 ] && UI_WORKERS=2; [ "$UI_WORKERS" -gt 4 ] && UI_WORKERS=4
fi

# Lint is part of "tests pass": install SwiftLint if it's missing, and fail
# rather than skip it silently. SKIP_LINT=1 skips it, and says so.
if [ -n "${SKIP_LINT:-}" ]; then
  note "lint       SKIPPED (SKIP_LINT set)"
else
  if ! command -v swiftlint >/dev/null; then
    if command -v brew >/dev/null; then
      step "Install SwiftLint (missing)"
      HOMEBREW_NO_AUTO_UPDATE=1 brew install swiftlint
    else
      echo "SwiftLint isn't installed and Homebrew isn't either. Install SwiftLint, or set SKIP_LINT=1 to skip it." >&2
      exit 1
    fi
  fi
  step "SwiftLint"
  T=$(now)
  if swiftlint --strict --quiet; then
    note "lint       ok   $(elapsed "$T")"
  else
    note "lint       FAIL $(elapsed "$T")"; FAILED=1
  fi
fi

step "Generate project"
generate_project

step "Build for testing"
T=$(now)
xcb "$LOGS/test-build.log" build-for-testing "${TEST_FLAGS[@]}" -destination "id=$UDID"
note "build      ok   $(elapsed "$T")"
wait "$BOOT_PID"

RESULTS="$ROOT/build/results"; mkdir -p "$RESULTS"

# run_tests <label> <log> <xcodebuild test args...>
run_tests() {
  local label="$1" log="$2"; shift 2
  local bundle="$RESULTS/$label-$(date +%H%M%S).xcresult"
  local T; T=$(now)
  set +e
  xcodebuild test-without-building "${TEST_FLAGS[@]}" -destination "id=$UDID" \
    -resultBundlePath "$bundle" "$@" >"$log" 2>&1
  local rc=$?
  set -e
  local counts
  counts=$(tally "$bundle" "$log")
  if [ $rc -ne 0 ]; then
    FAILED=1
    note "$(printf '%-10s FAIL %s  %s' "$label" "$(elapsed "$T")" "$counts")"
    grep -E "error: |Test [Cc]ase .* failed|\*\* TEST .* FAILED" "$log" | head -30 || true
    echo "full log: $log"
  else
    note "$(printf '%-10s ok   %s  %s' "$label" "$(elapsed "$T")" "$counts")"
  fi
  flaky "$log"
  slowest "$bundle"
}

# Test outcomes from a log, in both xcodebuild formats:
#   serial:   Test Case '-[BindleTests.FooTests testBar]' passed (0.1 seconds).
#   parallel: Test case 'FooTests.testBar()' passed on 'Clone 1 of ...' (3.2 seconds)
# Prints "<name> <passed|failed>" per run of a test, retries included.
outcomes() {
  { grep -oE "Test [Cc]ase '[^']+' (passed|failed)" "$1" || true; } | sed -E \
    -e "s/Test [Cc]ase '-?\[?([^]']*)\]?' (passed|failed)/\1 \2/" \
    -e 's/^[A-Za-z]+Tests\.([A-Za-z]+Tests) /\1./' -e 's/\(\)//'
}

# "N tests, M failed" from the result bundle, else from the log (where a test
# counts as failed only if no run of it passed).
tally() {
  xcrun xcresulttool get test-results summary --path "$1" 2>/dev/null | /usr/bin/python3 -c '
import json, sys
d = json.load(sys.stdin)
print("%d tests, %d failed" % (d["totalTestCount"], d["failedTests"]), end="")
' 2>/dev/null && return
  outcomes "$2" | awk '{ seen[$1]=1; if ($2=="passed") ok[$1]=1 }
    END { n=0; f=0; for (t in seen) { n++; if (!ok[t]) f++ }; printf "%d tests, %d failed", n, f }'
}

# Flaky: failed once, then passed on the retry.
flaky() {
  outcomes "$1" | awk '$2=="failed"{bad[$1]=1} $2=="passed"{ok[$1]=1}
    END { for (t in bad) if (ok[t]) print "FLAKY: " t " failed, then passed on retry" }'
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

if [ "$MODE" = "all" ] && [ "$RUN_UI_TESTS" != "1" ]; then
  note "ui         SKIPPED (paused until launch; RUN_UI_TESTS=1 runs them)"
fi

if { [ "$MODE" = "all" ] && [ "$RUN_UI_TESTS" = "1" ]; } || [ "$MODE" = "ui" ]; then
  ONLY=(-only-testing:BindleUITests)
  if [ $# -gt 0 ]; then ONLY=(); for c in "$@"; do ONLY+=("-only-testing:BindleUITests/$c"); done; fi
  step "UI tests on $UI_WORKERS parallel simulators"
  run_tests ui "$LOGS/ui.log" "${ONLY[@]}" \
    -parallel-testing-enabled YES -parallel-testing-worker-count "$UI_WORKERS" \
    -retry-tests-on-failure -test-iterations 2
fi

printf "\n==> Summary ($(git rev-parse --short HEAD), $(elapsed "$START") total)$SUMMARY\n"
exit $FAILED
