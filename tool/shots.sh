#!/usr/bin/env bash
# The app on an emulator (android) or a simulator (ios), with a picture every few seconds in shots/.
set -uo pipefail
mkdir -p shots
if [ "$1" = ios ]; then
  id=$(xcrun simctl list devices available | grep -E '^ +iPhone' | head -1 | grep -oE '[0-9A-F-]{36}')
  xcrun simctl boot "$id"; xcrun simctl bootstatus "$id" -b
  shot() { xcrun simctl io "$id" screenshot "$1" >/dev/null 2>&1; }
else
  id=emulator-5554
  shot() { adb exec-out screencap -p > "$1"; }
fi
( n=100; while sleep 2; do n=$((n + 1)); shot "shots/$n.png"; done ) & camera=$!
flutter test integration_test/app_test.dart -d "$id"; result=$?
kill "$camera"
# those before the app opened, and those that repeat, say nothing
last=; for f in shots/*.png; do now=$(cksum < "$f"); [ "$now" = "$last" ] && rm "$f"; last=$now; done
exit "$result"
