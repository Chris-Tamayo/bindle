#!/usr/bin/env bash
# How many cards a whole-page scan gets right (Mac only). Builds the app's own
# page scan code for Mac Catalyst, draws page photos from catalog pictures
# (a page on a screen with browser tabs and a Dock, a binder on a table) and
# looks every pocket up in the live catalog, read only.
#   scripts/page-check.sh            Chris's first page, then 18 mixed pages
#   scripts/page-check.sh --first    Chris's first page only
#   scripts/page-check.sh --odd      half of the mixed pages; --even the rest
#                                    (after a first run; NO_BUILD=1 skips compiling)
#   scripts/page-check.sh --promos   three pages of Black Star promos
#   scripts/page-check.sh photo.jpg  a real photo of Chris's first page, or with
#                                    --eevee of the "Eevee evolutions" page
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/page-check
sdk=$(xcrun --sdk macosx --show-sdk-path)
support="$sdk/System/iOSSupport"
lattice=(Core/Scan/PocketLattice.swift Core/Scan/CardNames.swift)
[ -f "${lattice[0]}" ] || lattice=()
# The app reads its list of names from the bundle, here the tool's folder.
[ ! -f Resources/Names/card-names.txt ] || cp Resources/Names/card-names.txt build/page-check/
[ -n "${NO_BUILD:-}" ] || swiftc -O -target arm64-apple-ios18.0-macabi -sdk "$sdk" ${FLAGS:-} \
  -Fsystem "$support/System/Library/Frameworks" -I "$support/usr/lib/swift" -L "$support/usr/lib/swift" \
  -o build/page-check/run scripts/page-check/main.swift ${lattice[@]+"${lattice[@]}"} \
  Core/Scan/{PageSplitter,CardRecognizer,ScanLookup,ScanMatcher,ScanReading,ScanVersions}.swift \
  Core/Models/{CardRef,PageGrid}.swift Core/Catalog/{CardCatalog,SupabaseCardCatalog}.swift \
  Core/Utilities/SearchNormalizer.swift Core/DesignSystem/CardImageLoader.swift
build/page-check/run "$@"
