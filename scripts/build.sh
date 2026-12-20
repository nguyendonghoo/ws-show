#!/bin/bash
# Build WS Show.app with swiftc (SwiftPM is broken on this Mac).
set -euo pipefail; shopt -s nullglob
cd "$(dirname "$0")/.."
APP="build/WS Show.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -target arm64-apple-macos14.0 -swift-version 5 -parse-as-library \
  -module-name WSShow \
  Sources/Core/*.swift Sources/App/*.swift Sources/App/UI/*.swift \
  -o "$APP/Contents/MacOS/WS Show"
cp Resources/Info.plist "$APP/Contents/"
for f in Resources/*; do [ "$(basename "$f")" = Info.plist ] || cp "$f" "$APP/Contents/Resources/"; done
codesign --force -s - "$APP" >/dev/null 2>&1
echo "built: $APP"
