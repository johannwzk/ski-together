#!/usr/bin/env python3
"""Checks on an emulator that an update of the app keeps what is on the phone:
a saved day, the group and a running recording. Used with the server people have, and
with the new one, whose messages and calls for help the old app does not know.

Usage: update.py <new apk> <server binary> <folder for pictures> <apk people have>
"""
import json, sys, time

from emulator import *

OLD = sys.argv[4]


def installed():
    return re.search(r"versionName=(\S+)", adb("shell", "dumpsys", "package", APP))[1]


def me():
    return next((m for m in api("GET", "/api/group", token=token)["members"] if m["name"] == "Alex"), {})


def seen_since(moment, seconds=60):
    """Whether the others get positions measured after a moment."""
    end = time.time() + seconds
    while time.time() < end:
        if (me().get("position") or {}).get("time", 0) > moment * 1000:
            return True
        time.sleep(2)
    return False


def days():
    return rows("ski.db", "SELECT id, name, start, end FROM sessions WHERE state = 'finished' ORDER BY start")


def points():
    return stored("SELECT count(*) FROM points") or 0


def check_group(when):
    check(f"the group is there {when}", bool(find("Ski day in See")))
    check(f"I see the friends {when}", bool(find("Lena")) and bool(find("Jonas")))
    check(f"the friends see me {when}", seen_since(time.time()))


server, token, code, lena = open_group(PHONE)
knows_help = api("GET", "/api/group", token=lena).get("canMessage", False)
if knows_help:
    api("PUT", "/api/me/message", {"kind": "waiting"}, token=token)
    api("PUT", "/api/me/help/a1", {"at": int(time.time() * 1000), "lat": TOP[0], "lon": TOP[1]}, token=lena)
try:
    become_root()
    adb("install", "-r", OLD, check=True)
    adb("shell", "cmd", "location", "set-location-enabled", "true")
    adb("logcat", "-c")
    print("version", installed(), flush=True)
    Skier().start()
    open_app()
    find("With friends", 60)
    join(PHONE, code)
    start_recording()
    print("\n== a day with the old version", flush=True)
    time.sleep(60)
    tap("My day")
    tap("^Stop$")
    tap("End and save", 8)
    time.sleep(5)
    before = days()
    check("a day is saved", len(before) == 1, before)
    tap("Together")
    tap("^Start$")
    check("records again", bool(find("Pause", 20)))
    time.sleep(20)
    check_group("before")
    shoot("40-before")

    print("\n== the update, while recording", flush=True)
    n, begin = points(), time.time()
    adb("install", "-r", APK, check=True)
    print("version", installed(), flush=True)
    check("the others see me again without opening the app", seen_since(begin + 5, 90))
    check("nothing recorded is lost", points() > n, f"{n}, then {points()}")
    time.sleep(10)
    open_app()
    check("still records", bool(find("Pause", 40)))
    shoot("41-after")
    check("the day is still there", days() == before, days())
    tap("^Together")  # the new version opens on "My day"
    check_group("after")
    check("I see that Lena needs help" if knows_help else "nobody needs help", bool(find("Needs help", 5)) == knows_help)
    tap("History")
    time.sleep(3)
    shoot("42-history")
    tap("My day")
    tap("^Stop$")
    tap("End and save", 8)
    time.sleep(5)
    check("the recording over the update is one day", len(days()) == 2, days())

    print("\n== by hand with the new version", flush=True)
    tap("Together")
    tap("^Start$")
    check("records by hand", bool(find("Pause", 20)))
    n = points()
    time.sleep(20)
    check("positions arrive", points() - n > 10, points() - n)
    api("PUT", "/api/meet", {"lat": BOTTOM[0], "lon": BOTTOM[1], "label": "Talstation"}, token=lena)
    check("a meeting point arrives", bool(find("Talstation")))
    shoot("43-meet")
    crashes = adb("logcat", "-d", "-b", "crash")
    check("no crash", f"Process: {APP}" not in crashes, crashes[:3000] if APP in crashes else "")
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    server.kill()
print("\nFAILED: " + "; ".join(failed) if failed else "\nAll steps worked")
sys.exit(bool(failed))
