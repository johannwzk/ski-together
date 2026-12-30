#!/usr/bin/env python3
"""Checks on an emulator that links and taps on notices lead to the app's one
start page and never put a second one on top: join links with the app closed and
open, and the notices about the meeting point and the ski times with the app open.

Usage: one_page.py <apk> <server binary> <folder for pictures>
"""
import json, re, sys, time

from emulator import *

MEET, SKI_TIME = 7354, 7355


def front():
    """The app a person looks at."""
    found = re.search(r"topResumedActivity=.*? ([\w.]+)/", adb("shell", "dumpsys", "activity", "activities"))
    return found[1] if found else ""


def one_page(what, name):
    """There is no way back on the page, and going back leaves the app."""
    find("Tab 2 of 3", 15)
    seen = [words(n) for n in nodes()]
    shoot(f"40-{name}")
    check(f"{what}: the start page", any("Tab 2 of 3" in w for w in seen), seen)
    check(f"{what}: no back arrow", "Back" not in seen, seen)
    tap("Tab 2 of 3")  # from the others, going back leads to this one first
    check(f"{what}: the app is in front", front() == APP, front())
    adb("shell", "input", "keyevent", "KEYCODE_BACK")
    time.sleep(3)
    check(f"{what}: going back leaves the app", front() not in ("", APP), front())
    open_app()
    time.sleep(3)


def ski_times_begin(minutes):
    """Sets ski times as the page for them does, for an app that is not recording."""
    day, hour, minute = adb("shell", "date '+%F %H %M'").split()
    times = json.dumps({"from": int(hour) * 60 + int(minute) + minutes, "to": 24 * 60, "days": [1, 2, 3, 4, 5, 6, 7],
                        "lastDay": day})
    adb("shell", "am", "force-stop", APP)
    # Having stopped by hand means not once more today.
    print(change("DELETE FROM kv WHERE k LIKE 'skiTimes%'; "
                 f"INSERT INTO kv VALUES('skiTimes', '{times}'); SELECT * FROM kv WHERE k LIKE 'skiTimes%';"), flush=True)
    open_app()


server, _, code, _ = open_group(PHONE)
mia = api("POST", "/api/groups", {"groupName": "Chalet crew", "memberName": "Mia", "color": 0xF57C00,
                                  "expiresAt": int(time.time() + 86400) * 1000})
try:
    become_root()
    install()
    for p in "ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION", "ACCESS_BACKGROUND_LOCATION", "POST_NOTIFICATIONS":
        adb("shell", "pm", "grant", APP, "android.permission." + p)
    adb("shell", "dumpsys", "deviceidle", "whitelist", "+" + APP)
    Skier().start()

    print("\n== join links", flush=True)
    join(PHONE, code)
    one_page("joining with the app never opened before", "join-first")
    check("the app is open", front() == APP, front())
    open_link(PHONE, mia["group"]["inviteCode"])
    check("asks with the app open", bool(find("Join .Chalet crew", 20)))
    shoot("41-join-open")
    tap("^Join$")
    time.sleep(8)
    one_page("joining with the app open", "joined-open")
    check("in the other group", len(api("GET", "/api/group", token=mia["token"])["members"]) == 2)
    adb("shell", "am", "force-stop", APP)
    open_link(PHONE, code)
    check("asks with the app closed", bool(find("Join .Ski day", 30)))
    shoot("42-join-closed")
    tap("Not now")
    one_page("a join link with the app closed", "asked-closed")

    print("\n== the notice about the meeting point", flush=True)
    start_recording()
    adb("shell", "input", "keyevent", "KEYCODE_HOME")
    api("PUT", "/api/meet", {"lat": 47.0772, "lon": 10.4712, "label": "Medrigalm"}, token=mia["token"])
    told(MEET, "tells about it", time.time(), "meet at Medrigalm", 90)
    tap_notice("Mia: .*meet at Medrigalm", "meet")
    check("tapping it shows the place", bool(find("How long it takes", 10)))
    tap("^Close$")
    one_page("the meeting point", "meet")

    print("\n== the notice of the ski times", flush=True)
    tap("^Stop$")
    tap("End and save", 8, needed=False)
    time.sleep(5)
    ski_times_begin(2)
    find("Tab 3 of 3", 30)
    tap("Tab 3 of 3")
    adb("shell", "input", "keyevent", "KEYCODE_HOME")
    began = time.time()
    while not notice(SKI_TIME) and time.time() < began + 180:
        time.sleep(3)
    check("recording starts by itself and says so", bool(notice(SKI_TIME)), notice(SKI_TIME))
    tap_notice("Recording started", "ski-time")
    if front() != APP:  # Android had put it together with the other one
        tap("Recording started", 5)
        time.sleep(4)
    check("tapping it shows the recording", bool(find("Pause", 15)))
    one_page("the ski times", "ski-time")
    check("no crash", f"Process: {APP}" not in adb("logcat", "-d", "-b", "crash"))
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    server.kill()
print("\nFAILED: " + "; ".join(failed) if failed else "\nAll steps worked")
sys.exit(bool(failed))
