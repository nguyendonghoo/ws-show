#!/bin/bash
# Ask the running app to render its own windows to build/snapshots/ (never captures the rest of the screen).
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf build/snapshots
pkill -USR1 -f "MacOS/WS Show"; sleep 1
for f in build/snapshots/window-*.png; do sips -Z 1600 "$f" --out "$f" >/dev/null; echo "$PWD/$f"; done
