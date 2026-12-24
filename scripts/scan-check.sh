#!/usr/bin/env bash
# How well the scanner reads real card pictures (Mac only, a few
# minutes). It builds the app's own parser and matcher into a small tool.
# --live also looks each card up in the live catalog (read only).
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
swiftc -O -o build/scan-check scripts/scan-check/main.swift Core/Scan/ScanReading.swift Core/Scan/ScanMatcher.swift Core/Scan/ScanVersions.swift Core/Scan/CardNames.swift \
  Core/Models/CardRef.swift Core/Catalog/CardCatalog.swift Core/Catalog/SupabaseCardCatalog.swift Core/Utilities/SearchNormalizer.swift
cp Resources/Names/card-names.txt build/
build/scan-check scripts/scan-check/cards.csv "$@"
