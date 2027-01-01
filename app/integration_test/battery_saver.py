#!/usr/bin/env python3
"""Checks on an emulator what Android's battery saver does to a recording with a dark
screen, that the phone says so itself, and that the friends are told before the GPS is off.

Usage: battery_saver.py <apk> <server binary> <folder for pictures>
"""
import sys, time

from emulator import *

NOTICE = 7360


def position():
    """What the group knows of the phone."""
    member = next(m for m in api("GET", "/api/group", token=jonas)["members"] if m["name"] == "Alex")
    return member.get("position") or {}


def told_friends(what, begin, on):
    while bool(position().get("batterySaver")) != on and time.time() < begin + 60:
        time.sleep(0.5)
    seconds = time.time() - begin
    check(what, bool(position().get("batterySaver")) == on and seconds < 20, f"after {seconds:.0f} s")


def saver(on, mode=None):
    """Mode 3 is Android's own; 2 stops every position with a dark screen, as some makers choose."""
    if mode is not None:
        adb("shell", "settings", "put", "global", "battery_saver_constants", f"location_mode={mode}")
    adb("shell", "dumpsys", "battery", "unplug" if on else "reset")
    time.sleep(1)
    begin = time.time()
    adb("shell", "cmd", "power", "set-mode", "1" if on else "0")
    time.sleep(1)
    print("battery saver:", adb("shell", "settings", "get", "global", "low_power").strip(), "location mode:",
          re.findall(r"(?:location_mode|locationMode|LocationMode)\S*", adb("shell", "dumpsys", "power"))[:4], flush=True)
    return begin


def points():
    return stored("SELECT count(*) FROM points") or 0


def in_the_dark(seconds):
    """How many points a while with a dark screen brings."""
    screen_off()
    before = points()
    time.sleep(seconds)
    return points() - before


network = Network()
network.start()
server, jonas, code, lena = open_group(PROXY)
try:
    become_root()
    install()
    Skier().start()
    open_app()
    find("With friends", 60)
    join(PROXY, code)
    start_recording()
    time.sleep(20)

    print("\n== Android's own battery saver spares a recording", flush=True)
    saver(True, mode=3)
    got = in_the_dark(60)
    check("it goes on recording", got > 30, f"{got} points in 60 s")
    check("and nobody is bothered", notice(NOTICE) is None and not position().get("batterySaver"), notice(NOTICE))
    saver(False)

    print("\n== one that stops the GPS with the screen", flush=True)
    wake_up()
    open_app()
    begin = saver(True, mode=2)
    told(NOTICE, "the phone says so", begin, "Battery saver", 10)
    told_friends("and so do the friends' apps", begin, True)
    adb("shell", "input", "keyevent", "KEYCODE_HOME")  # as after changing it in the phone's settings
    time.sleep(2)
    open_app()
    check("the app shows it too", bool(find("Battery saver", 15)))
    shoot("10-in-the-app")
    got = in_the_dark(90)
    check("there really are no positions", got < 20, f"{got} points in 90 s")
    check("said once", shown(NOTICE) == 1, shown(NOTICE))
    # The recorder's own notice says "Battery saver is on" too, and only opens the app.
    tap_notice("With the screen off", "battery-saver")
    # Not whether it stays: the settings of the Android 16 emulator crash on this page.
    opened = re.findall(r"START u0 {act=(android.settings.BATTERY_SAVER_SETTINGS)", adb("logcat", "-d"))
    check("a tap leads to the setting", bool(opened), opened)

    print("\n== off again", flush=True)
    begin = saver(False)
    told_friends("the friends know", begin, False)
    check("the notice is gone", notice(NOTICE) is None, notice(NOTICE))
    open_app()
    check("and in the app too", not find("Battery saver", 5))
    got = in_the_dark(60)
    check("recording goes on", got > 30, f"{got} points in 60 s")

    print("\n== and on again", flush=True)
    wake_up()
    begin = saver(True, mode=2)
    told(NOTICE, "it is said again", begin, "Battery saver", 10)
    shoot("20-again")
    check("no crash", f"Process: {APP}" not in adb("logcat", "-d", "-b", "crash"))
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    server.kill()
print("\nFAILED: " + "; ".join(failed) if failed else "\nAll steps worked")
sys.exit(bool(failed))
