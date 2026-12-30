#!/usr/bin/env python3
"""Checks on an emulator that the help page shows where the phone is without a
recording and without a dialog of Google's, with "Location Accuracy" off and on.

Usage: own_position.py <apk> <server binary> <folder for pictures> [old]
"""
import sys, time

from emulator import *

OLD = "old" in sys.argv[4:]
sdk = int(adb("shell", "getprop", "ro.build.version.sdk"))
dialogs = sdk < 31 or OLD
DIALOG = "Location Accuracy|better experience|Google.s location service"


def seen():
    return " | ".join(words(n) for n in nodes() if words(n))


def accurate():
    return "network" in adb("shell", "settings", "get", "secure", "location_providers_allowed")


def set_accuracy(on):
    value = "1" if on else "0"
    for name in ("network_location_opt_in", "use_location_for_services"):
        print(adb("shell", "content", "insert", "--uri", "content://com.google.settings/partner",
                  "--bind", f"name:s:{name}", "--bind", f"value:s:{value}"))
    adb("shell", "cmd", "location", "set-location-enabled", "false")
    time.sleep(2)
    adb("shell", "cmd", "location", "set-location-enabled", "true")
    time.sleep(8)
    if accurate() != on:
        for action in ("-n com.google.android.gms/.location.settings.LocationAccuracyV31Activity",
                       "-a com.google.android.gms.location.settings.LOCATION_ACCURACY"):
            started = adb("shell", f"am start -W {action} 2>&1")
            print(started)
            if "Error" in started:
                continue
            time.sleep(4)
            switches = [n for n in nodes() if n.get("checkable") == "true" or "Switch" in n.get("class")]
            print([(n.get("class"), n.get("checked"), n.get("bounds")) for n in switches])
            if switches:
                x1, y1, x2, y2 = box(switches[-1])
                adb("shell", "input", "tap", str((x1 + x2) // 2), str((y1 + y2) // 2))
            else:
                tap("^Improve Location Accuracy$", 2, needed=False)
            time.sleep(3)
            tap("(?i)^(turn on|agree|ok)$", 2, needed=False)
            time.sleep(3)
            shoot(f"setting-{value}")
            if accurate() == on:
                break
    adb("shell", "input", "keyevent", "KEYCODE_HOME")
    print(adb("shell", "settings", "get", "secure", "location_providers_allowed"), flush=True)
    check(f"Location Accuracy is {'on' if on else 'off'}", accurate() == on)


def place():
    """The coordinates on the page."""
    return re.search(r"North [\d.°′'\" ]+.{0,40}", seen())


def help_page(on):
    name = "on" if on else "off"
    print(f"\n== Location Accuracy {name}", flush=True)
    set_accuracy(on)
    adb("shell", "am", "force-stop", APP)
    open_app()
    tap("^Together")
    time.sleep(5)
    page = seen()
    check("no dialog over the map", not re.search(DIALOG, page), page)
    begin, known = time.time(), False
    while not known and time.time() < begin + 60:
        tap("Go to my position")
        page = seen()
        known = "Go to my position" in page and "position is not known" not in page
        time.sleep(0 if known else 5)
    check("the map knows where I am", known, f"after {time.time() - begin:.0f} s")
    check("still no dialog over the map", not re.search(DIALOG, page))
    shoot(f"{name}-map")
    tap("Tell your friends")
    tap("^Call for help$")
    begin = time.time()
    time.sleep(6)
    page = seen()
    dialog = bool(re.search(DIALOG, page))
    shoot(f"{name}-help")
    if dialogs and not on:
        print("dialog, as expected:" if dialog else "no dialog:", page)
        if OLD:
            check("the old way does open the dialog", dialog, page)
        adb("shell", "input", "keyevent", "KEYCODE_BACK")
        return
    check("no dialog over the help page", not dialog, page)
    check("it can be called for help", "Hold to call for help" in page or bool(find("Hold to call", 5)), page)
    found = find("North 47", 30)
    check("the position is there", bool(found), f"after {time.time() - begin:.0f} s")
    first = place()
    time.sleep(20)
    second = place()
    check("it goes along", bool(first and second) and first[0] != second[0], f"{first and first[0]} -> {second and second[0]}")
    check("and is fresh", not re.search("You were here", seen()), seen())


server, jonas, code, lena = open_group(PHONE)
try:
    become_root()
    install()
    for p in ("ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION", "POST_NOTIFICATIONS"):
        adb("shell", "pm", "grant", APP, f"android.permission.{p}")
    Skier().start()
    open_app()
    find("With friends", 60)
    join(PHONE, code)
    print("as delivered:", adb("shell", "settings", "get", "secure", "location_providers_allowed"))
    help_page(False)
    help_page(True)
    check("nothing is recorded", stored("SELECT count(*) FROM sessions") == 0)
    check("no crash", f"Process: {APP}" not in adb("logcat", "-d", "-b", "crash"))
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    server.kill()
print("\nFAILED: " + "; ".join(failed) if failed else "\nAll steps worked")
sys.exit(bool(failed))
