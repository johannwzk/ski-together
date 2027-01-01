#!/usr/bin/env bash
# Proves on an emulator that a recording survives what phones do to it: screen
# off, deep sleep, swiping the app away, killing its process, installing an update.
# Usage: recording_survives.sh <apk built from recorder_probe.dart>
set -euo pipefail

app=io.github.johannwzk.skitogether
work=$(mktemp -d)
failed=0

step() { echo; echo "=== $*"; }
check() { # <description> <command...>
  local what=$1; shift
  if "$@"; then echo "ok    $what"; else echo "FAIL  $what"; failed=1; fi
}

# Runs a query on a copy of the database. Copying is not atomic, so try again.
query() {
  local i
  for i in 1 2 3 4 5; do
    rm -f "$work"/ski.db*
    for f in ski.db ski.db-wal; do
      adb exec-out cat "/data/data/$app/files/$f" > "$work/$f" 2>/dev/null || true
    done
    if sqlite3 "$work/ski.db" "$1" 2>/dev/null; then return; fi
    sleep 1
  done
  echo 0
}
points() { query 'SELECT count(*) FROM points'; }
pid() { adb shell pidof $app || true; }
service_runs() { adb shell dumpsys activity services $app | grep -q 'isForeground=true'; }
at_least() { echo "      $1 points, expected at least $2"; [ "$1" -ge "$2" ]; }

# Lets time pass and checks that nearly every position sent became a point. The
# emulator is at times too busy to take one every second.
records_for() { # <seconds> <description>
  local before after sent
  before=$(points); sent=$(cat "$work/sent"); sleep "$1"
  after=$(points); sent=$(($(cat "$work/sent") - sent))
  echo "      $sent positions sent in $1 seconds"
  check "enough positions were sent" [ "$sent" -ge $(($1 / 2)) ]
  check "$2" at_least $((after - before)) $((sent * 8 / 10))
}

step "Install"
# Restarts adb on the device; just after booting the connection may break.
for _ in $(seq 10); do
  adb root || true
  sleep 3
  [ "$(timeout 20 adb shell id -u | tr -d '\r')" = 0 ] && break
done
adb install -r "$1"
for p in ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION ACCESS_BACKGROUND_LOCATION POST_NOTIFICATIONS; do
  adb shell pm grant $app android.permission.$p
done
adb shell dumpsys deviceidle whitelist +$app
adb shell cmd location set-location-enabled true
adb logcat -c || true

# A skier going down, about one position per second.
echo 0 > "$work/sent"
(
  i=0 sent=0
  while true; do
    adb emu geo fix 1.0 "$(awk "BEGIN{printf \"%.6f\", 45 - $i * 0.00007}")" $((2500 - i)) 10 >/dev/null 2>&1 &&
      sent=$((sent + 1)) && echo $sent > "$work/sent.new" && mv "$work/sent.new" "$work/sent" || true
    i=$((i + 1)); sleep 1
  done
) &
feeder=$!
finish() {
  kill $feeder 2>/dev/null || true
  adb logcat -d > logcat.txt || true
  adb shell dumpsys activity services $app > services.txt || true
}
trap finish EXIT

step "Start recording"
adb shell am start -W -n $app/.MainActivity
for _ in $(seq 60); do [ "$(points)" -gt 5 ] && break; sleep 2; done
check "foreground service runs" service_runs
sleep 10 # the emulator takes no positions for some seconds while the app still starts
records_for 30 "records with the screen on"

step "Screen off and forced deep sleep"
adb shell input keyevent KEYCODE_SLEEP
adb shell dumpsys battery unplug
adb shell dumpsys deviceidle force-idle
records_for 60 "records in deep sleep"
adb shell dumpsys deviceidle unforce
adb shell dumpsys battery reset

step "Swipe the app away"
adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard; sleep 2
adb shell input keyevent KEYCODE_HOME; sleep 2
# What the launcher calls when a card is swiped away; the gesture itself is not
# reliable on an emulator.
task=$(adb shell am stack list | tr -d '\r' | sed -n "s/.*taskId=\([0-9]*\): $app.*/\1/p" | head -1)
echo "      task ${task:-none}"
adb shell am stack remove "$task"; sleep 3
no_task() { ! adb shell dumpsys activity recents | grep -q "Recent #.*$app"; }
check "the app is gone from the recent apps" no_task
records_for 30 "records after swiping away"

step "Kill the process"
old=$(pid); before=$(points)
adb shell kill -9 "$old"
for _ in $(seq 40); do now=$(pid); [ -n "$now" ] && [ "$now" != "$old" ] && break; sleep 1; done
echo "      process $old, now ${now:-none}"
sleep 10
check "nothing recorded was lost" at_least "$(points)" "$before"
check "the service is back by itself" service_runs
records_for 30 "records after the kill"

step "Install an update while recording"
before=$(points)
adb install -r "$1"
for _ in $(seq 40); do [ -n "$(pid)" ] && break; sleep 1; done
sleep 10
check "nothing recorded was lost" at_least "$(points)" "$before"
check "the service is back by itself" service_runs
records_for 30 "records after the update"

step "Kill it without permission for background location"
adb shell pm revoke $app android.permission.ACCESS_BACKGROUND_LOCATION; sleep 2
old=$(pid); [ -n "$old" ] && adb shell kill -9 "$old"
sleep 40
told() { adb shell dumpsys notification --noredact | grep -q 'Recording was interrupted'; }
check "a notification says that recording stopped" told
before=$(points)
adb shell am start -W -n $app/.MainActivity; sleep 10
check "nothing recorded was lost" at_least "$(points)" "$before"
records_for 30 "records again once the app is opened"

step "Result"
check "everything is one session" [ "$(query 'SELECT count(*) FROM sessions')" = 1 ]
crashes() { adb logcat -d -b crash | grep -q "Process: $app"; }
no_crashes() { ! crashes; }
check "no crash" no_crashes
adb logcat -d -b crash | head -40
echo "Longest gaps between points, in seconds, and when they began:"
query "SELECT (n - t) / 1000.0, datetime(t / 1000, 'unixepoch') FROM
  (SELECT t, lead(t) OVER (ORDER BY i) n FROM points) WHERE n - t > 2500 ORDER BY 1 DESC LIMIT 10"
query "SELECT count(*) || ' points, height ' || min(ele) || ' to ' || max(ele) ||
  ', speed up to ' || max(speed) FROM points"
exit $failed
