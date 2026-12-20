#!/bin/bash
# Build WS Show.app with swiftc (SwiftPM is broken on this Mac).
# Safe while the app is running: the binary is swapped by rename and resources are only replaced when changed,
# so a running copy keeps its fonts (no "?" boxes). Restart the app to use the new build.
set -euo pipefail; shopt -s nullglob
cd "$(dirname "$0")/.."
APP="build/WS Show.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -target arm64-apple-macos14.0 -swift-version 5 -parse-as-library \
  -module-name WSShow \
  Sources/Core/*.swift Sources/App/*.swift Sources/App/UI/*.swift \
  -o "build/WS Show.new"
mv -f "build/WS Show.new" "$APP/Contents/MacOS/WS Show"
cmp -s Resources/Info.plist "$APP/Contents/Info.plist" || cp Resources/Info.plist "$APP/Contents/"
for f in Resources/*; do
  n=$(basename "$f"); [ "$n" = Info.plist ] && continue
  cmp -s "$f" "$APP/Contents/Resources/$n" || cp "$f" "$APP/Contents/Resources/$n"
done
codesign --force -s - "$APP" >/dev/null 2>&1
# MCP server for agents (shares Core + Importer with the app)
swiftc -O -target arm64-apple-macos14.0 -swift-version 5 -parse-as-library -module-name WSShowMCP \
  Sources/Core/*.swift Sources/App/Importer.swift Sources/MCP/main.swift -o build/wsshow-mcp.new
mv -f build/wsshow-mcp.new build/wsshow-mcp
echo "built: $APP + build/wsshow-mcp"
