#!/bin/bash
# Compile Core (+ Importer) with the test harness and run it.
set -euo pipefail; shopt -s nullglob
cd "$(dirname "$0")/.."
mkdir -p build
EXTRA=""; [ -f Sources/App/Importer.swift ] && EXTRA="Sources/App/Importer.swift"
swiftc -target arm64-apple-macos14.0 -swift-version 5 -module-name WSShowTests \
  Sources/Core/*.swift $EXTRA Tests/*.swift -o build/tests
build/tests "$@"
