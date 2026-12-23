#!/usr/bin/env bash
# How well the scanner reads real Japanese card pictures (Mac only, a few
# minutes). It builds the app's own parser and matcher into a small tool.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
swiftc -O -o build/scan-check scripts/scan-check/main.swift Core/Scan/ScanReading.swift Core/Scan/ScanMatcher.swift \
  Core/Models/CardRef.swift Core/Catalog/CardCatalog.swift Core/Utilities/SearchNormalizer.swift
build/scan-check scripts/scan-check/cards.csv
