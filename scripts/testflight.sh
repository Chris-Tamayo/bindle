#!/bin/bash
# Archive the Release build and upload it to TestFlight.
# Run it from a clean checkout of origin/main (Docs/launch/app-store.md, 6).
#
#   scripts/testflight.sh --check   # archive and check it, upload nothing
#   scripts/testflight.sh           # archive, check, upload
#
# Either way it can register the app ID and make signing files with Apple.
# To upload the same commit twice, set BUILD_NUMBER to a higher number.
# Signs with the Apple account signed in to Xcode. To use an App Store Connect
# API key instead, set ASC_KEY_PATH, ASC_KEY_ID and ASC_ISSUER_ID.
source "$(dirname "$0")/lib.sh"

UPLOAD=1
[ "${1:-}" = "--check" ] && UPLOAD=0
OUT="$ROOT/build/testflight"
ARCHIVE="$OUT/MyBinder.xcarchive"
BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD)}"

if [ "$UPLOAD" = 1 ] && [ -n "$(git status --porcelain)" ]; then
  echo "Uncommitted changes: commit them first, so the build matches a commit." >&2; exit 1
fi

AUTH=(-allowProvisioningUpdates)
if [ -n "${ASC_KEY_PATH:-}" ]; then
  AUTH+=(-authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
fi

step "Generate project"
generate_project

step "Archive build $BUILD_NUMBER ($(git rev-parse --short HEAD))"
rm -rf "$OUT"; mkdir -p "$OUT"
xcb "$LOGS/archive.log" archive -project Bindle.xcodeproj -scheme Bindle -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath "$DD" -archivePath "$ARCHIVE" \
  "${AUTH[@]}" CURRENT_PROJECT_VERSION="$BUILD_NUMBER"

step "Check the archive"
APP=$(find "$ARCHIVE/Products/Applications" -maxdepth 1 -name '*.app' | head -1)
plist() { /usr/libexec/PlistBuddy -c "Print $1" "$APP/Info.plist"; }
expect() {
  local value; value=$(plist "$1")
  echo "$1 = $value"
  if [ "$value" != "$2" ]; then echo "Expected $2" >&2; exit 1; fi
}
expect CFBundleDisplayName MyBinder
expect CFBundleVersion "$BUILD_NUMBER"
expect BindleEnvironment production
expect BindleSupabaseURL https://api.mybinder.tamago.studio
expect BindleAuth cognito
for key in CFBundleIdentifier CFBundleShortVersionString BindleSupabaseAnonKey BindleCognitoClientID BindleCognitoDomain; do
  value=$(plist "$key")
  if [ -z "$value" ]; then echo "$key is empty" >&2; exit 1; fi
  echo "$key = $value"
done
[ -f "$APP/PrivacyInfo.xcprivacy" ] || { echo "PrivacyInfo.xcprivacy is missing" >&2; exit 1; }

if [ "$UPLOAD" = 0 ]; then echo; echo "Archive is good. Nothing uploaded."; exit 0; fi

step "Upload to App Store Connect"
cat > "$OUT/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>destination</key><string>upload</string>
	<key>manageAppVersionAndBuildNumber</key><false/>
	<key>signingStyle</key><string>automatic</string>
	<key>teamID</key><string>$(/usr/libexec/PlistBuddy -c 'Print ApplicationProperties:Team' "$ARCHIVE/Info.plist")</string>
</dict>
</plist>
PLIST
xcb "$LOGS/upload.log" -exportArchive -archivePath "$ARCHIVE" -exportPath "$OUT/export" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" "${AUTH[@]}"

echo
echo "Uploaded build $BUILD_NUMBER. Apple usually takes 5 to 30 minutes to process it."
