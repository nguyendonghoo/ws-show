#!/bin/bash
# Build samples/Demo.wsshow (run scripts/make-samples.sh first).
set -euo pipefail
cd "$(dirname "$0")/.."
swiftc -target arm64-apple-macos14.0 -swift-version 5 -module-name Demo Sources/Core/*.swift Sources/App/Importer.swift scripts/demo/main.swift -o build/make-demo
build/make-demo "$PWD"
