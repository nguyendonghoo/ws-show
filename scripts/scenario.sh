#!/bin/bash
# Runs the in-app operator scenario test on a fresh demo show. Results: build/scenario.log, trace: build/engine.log
cd "$(dirname "$0")/.."
scripts/make-demo-show.sh >/dev/null 2>&1
pkill -f "MacOS/WS Show"; sleep 0.5
rm -f build/scenario.log build/engine.log
WSSHOW_SHOW="$PWD/samples/Demo.wsshow" WSSHOW_SCENARIO=1 WSSHOW_TRACE=1 WSSHOW_WINDOWED_OUTPUT=1 "build/WS Show.app/Contents/MacOS/WS Show" > build/run.log 2>&1 &
for i in $(seq 1 60); do
  sleep 3
  grep -q "^DONE" build/scenario.log 2>/dev/null && break
  pgrep -f "MacOS/WS Show" >/dev/null || { echo "APP DIED"; break; }
done
grep -v "^  " build/scenario.log
pkill -f "MacOS/WS Show" 2>/dev/null; true
