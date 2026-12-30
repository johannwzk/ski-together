#!/usr/bin/env python3
"""Checks on an emulator that a route ends where a piste was tapped, that it is
removed with a tap and with a long press, and that a place of one's own is kept.

Usage: routes_by_tapping.py <apk> <server binary> <folder for pictures>
"""
import json, math, struct, subprocess, sys, time

from emulator import *

# In the middle of a red piste, more than a kilometre from both ends and from any other.
HALFWAY = (47.06853, 10.44866, 1330)
ME = (0x1E, 0x88, 0xE5)  # the colour nobody has changed


def my_dot():
    """Where the map shows me. Pictures of the map are all there is to go by."""
    raw = subprocess.run(["adb", "exec-out", "screencap"], capture_output=True).stdout
    width, height = struct.unpack("<II", raw[:8])
    pixels = raw[len(raw) - width * height * 4:]
    found = []
    for y in range(int(height * 0.12), int(height * 0.75), 3):
        for x in range(0, int(width * 0.85), 3):
            i = (y * width + x) * 4
            if all(abs(pixels[i + n] - ME[n]) < 6 for n in range(3)):
                found.append((x, y))
    if len(found) < 5:
        return None
    return tuple(sorted(p[n] for p in found)[len(found) // 2] for n in (0, 1))


def go_to(place):
    """Moves the phone and the map there, and returns the point on the screen."""
    skier.bottom = place
    time.sleep(12)
    at = None
    for _ in range(4):
        tap("Go to my position")
        time.sleep(8)
        at = my_dot()
        if at:
            break
    check("the map shows me", bool(at), at)
    return at or (400, 900)


def press(at, millis=60):
    x, y = map(str, at)
    adb("shell", "input", "swipe", x, y, x, y, str(millis))
    time.sleep(3)


def metres(a, b):
    north = (a[0] - b[0]) * 111320
    return math.hypot(north, (a[1] - b[1]) * 111320 * math.cos(math.radians(a[0])))


def book():
    text = stored("SELECT v FROM kv WHERE k = 'routes'", file="ski-phone.db")
    return json.loads(text) if text else {}


def goal():
    """Where the route on the map ends."""
    route = book().get("following")
    return route and (route["stops"][-1]["lat"], route["stops"][-1]["lon"])


server, jonas, code, lena = open_group(PHONE)
try:
    become_root()
    install()
    for p in ("ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION", "POST_NOTIFICATIONS"):
        adb("shell", "pm", "grant", APP, f"android.permission.{p}")
    skier = Skier()
    skier.moving = False
    skier.start()
    open_app()
    find("With friends", 60)
    join(PHONE, code)
    tap("^Together")
    time.sleep(20)  # the pistes have to be there

    print("\n== a route to the middle of a piste", flush=True)
    middle = go_to(HALFWAY)
    # The route starts in the valley.
    skier.bottom = BOTTOM
    time.sleep(15)
    press(middle)
    shoot("10-piste")
    check("a tap on the piste tells its name", bool(find("Familien-Talabfahrt", 10)))
    tap("^Route here$")
    tap("^Up to red$", 5, needed=False)
    time.sleep(8)
    shoot("11-route")
    end = goal()
    off = metres(end, HALFWAY) if end else None
    check("the route ends where the finger was", off is not None and off < 60, f"{off} m away")

    print("\n== removing it", flush=True)
    tap("^Remove route$")
    check("a tap on the cross removes it", not goal())
    shoot("12-removed")
    tap("^Undo$", 4)
    check("and it can be brought back", goal() == end)
    # I stand at its start.
    start = go_to(BOTTOM)
    press(start, 900)
    shoot("13-long-press")
    check("a long press only asks", goal() == end)
    tap("^Remove route$")
    check("and then removes it", not goal())

    print("\n== a place of my own", flush=True)
    time.sleep(6)
    press((start[0], start[1] - 330), 900)
    shoot("20-any-place")
    tap("^Save this place$")
    shoot("21-name")
    tap("^Save$")
    time.sleep(3)
    shoot("22-saved")
    check("it is kept", len(book().get("places", [])) == 1, book().get("places"))
    adb("shell", "am", "force-stop", APP)
    open_app()
    tap("^Together")
    tap("^Search")
    check("the search shows it after a new start", bool(find("My place", 15)))
    shoot("23-search")
    tap("My place")
    tap("^Route here$")
    time.sleep(8)
    shoot("24-route-to-it")
    check("a route leads there", bool(goal()))
    check("no crash", f"Process: {APP}" not in adb("logcat", "-d", "-b", "crash"))
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    server.kill()
print("\nFAILED: " + "; ".join(failed) if failed else "\nAll steps worked")
sys.exit(bool(failed))
