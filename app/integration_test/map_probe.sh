#!/bin/bash
# Takes pictures of map_probe.dart on the running emulator. Usage: map_probe.sh <apk> <folder>
set -euo pipefail
app=io.github.johannwzk.skitogether
mkdir -p "$2"
adb install -r -g "$1"
adb shell cmd location set-location-enabled true
adb emu geo fix 10.4665 47.0805 1200 10
adb logcat -c
adb shell am start -W -n $app/.MainActivity
for i in 1 2 3; do
  sleep 15
  adb emu geo fix 10.4666 47.0804 1205 10
  adb exec-out screencap -p > "$2/$i.png"
done
adb logcat -d > "$2/logcat.txt"
