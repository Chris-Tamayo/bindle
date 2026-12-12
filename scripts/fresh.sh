#!/bin/bash
# Build the current checkout and install it on the "MyBinder Fresh" simulator
# over the existing app, keeping Chris's data, then launch it.
# Run this FIRST for every change, before any tests (see CLAUDE.md).
#
#   scripts/fresh.sh            # build, install, launch
#   FRESH_SIM="Other name" scripts/fresh.sh
source "$(dirname "$0")/lib.sh"

SIM_NAME="${FRESH_SIM:-MyBinder Fresh}"
START=$(now)

UDID=$(sim_udid "$SIM_NAME")
if [ -z "$UDID" ]; then echo "No simulator named \"$SIM_NAME\" (xcrun simctl list devices)" >&2; exit 1; fi

# Boot in the background while the project generates and the app builds.
( boot_sim "$UDID" ) & BOOT_PID=$!

step "Generate project"
generate_project

step "Build the app for $SIM_NAME"
T=$(now)
xcb "$LOGS/fresh-build.log" build "${BUILD_FLAGS[@]}" -destination "id=$UDID"
echo "built in $(elapsed "$T")"

APP=$(find "$DD/Build/Products/Debug-iphonesimulator" -maxdepth 1 -name '*.app' | head -1)
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$APP/Info.plist")

step "Install $BUNDLE_ID on $SIM_NAME (data kept)"
wait "$BOOT_PID"
# Bring the device forward if a Simulator app is installed (Xcode 27 has none).
open -b com.apple.iphonesimulator --args -CurrentDeviceUDID "$UDID" 2>/dev/null || true
xcrun simctl terminate "$UDID" "$BUNDLE_ID" 2>/dev/null || true
xcrun simctl install "$UDID" "$APP"
xcrun simctl launch "$UDID" "$BUNDLE_ID" >/dev/null

echo
echo "Installed $(git rev-parse --short HEAD) on $SIM_NAME in $(elapsed "$START")."
