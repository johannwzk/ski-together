#!/usr/bin/env python3
"""Checks on an emulator that a route ends where a piste was tapped, that it is
removed with a tap and with a long press, and that a place of one's own is kept.

Usage: routes_by_tapping.py <apk> <server binary> <folder for pictures>
"""
import json, math, struct, subprocess, sys, time

from emulator import *

# On two red pistes, each time in the middle and with no other for hundreds of metres.
# The route to the first does not pass the second: it would hide the red there.
HALFWAY = (47.06853, 10.44863, 1457)
ANOTHER = (47.07109, 10.45897, 1487)
RED, YELLOW = (0xCE, 0x3F, 0x45), (0xFF, 0xC8, 0x00)


def needs(what, ok, detail=""):
    """What all the rest builds on: without it the rest would say nothing."""
    check(what, ok, detail)
    if not ok:
        shoot("gave-up")
        raise SystemExit("gave up: " + what)


def go_to(place, name):
    """Moves the phone there, and the map to it: every place here lies on a red piste."""
    skier.bottom = place
    there, begin = False, time.time()
    # Android can need more than a minute for its first position on an emulator.
    while not phone_is_at(place) and time.time() < begin + 180:
        time.sleep(3)
    time.sleep(3)
    while not there and time.time() < begin + 200:
        tap("Go to my position")
        time.sleep(6)
        at, middle = nearest(RED)
        there = bool(at) and math.dist(at, middle) < 130
    shoot(name)
    needs("the map shows where I am", there, f"after {time.time() - begin:.0f} s, {at}, middle {middle}")


def phone_is_at(place):
    """Whether Android has found the place. Until then the map shows the one before."""
    known = re.search(r"Location\[fused ([-\d.]+),([-\d.]+)", adb("shell", "dumpsys", "location"))
    return bool(known) and metres((float(known[1]), float(known[2])), place) < 30


def nearest(colour):
    """The spot of this colour closest to the middle of the map's free part, and that middle.
    The map puts me there, or further left where the buttons take two columns;
    my dot itself is not drawn on every emulator."""
    button = find("Go to my position")
    if not button:
        needs("the map is on the screen", False)
    lowest = button[1]
    raw = subprocess.run(["adb", "exec-out", "screencap"], capture_output=True).stdout
    width, height = struct.unpack("<II", raw[:8])
    pixels = raw[len(raw) - width * height * 4:]
    one = dp()
    x0, x1, y0, y1 = 56 * one, width - 124 * one, 160 * one, lowest
    middle = (x0 + x1) / 2, (y0 + y1) / 2
    hits = []
    for y in range(int(y0), int(y1), 2):
        for x in range(int(x0), int(x1), 2):
            i = (y * width + x) * 4
            if all(abs(pixels[i + n] - colour[n]) < 8 for n in range(3)):
                hits.append((x, y))
    return min(hits, key=lambda p: math.dist(p, middle), default=None), middle


def restart_play_services():
    """As when they update themselves. The emulator's GPS reports in a burst once or twice a second,
    and Android hangs if they end just then: in 4 of 7 runs. So this waits for the longer pause."""
    pid = adb("shell", "pidof", "com.google.android.gms.persistent").strip()
    reports = subprocess.Popen(["adb", "shell", "timeout 20 logcat -v epoch -T 1 -s android.hardware.gnss-service.ranchu"],
                               stdout=subprocess.PIPE, text=True, errors="replace")
    bursts, last, chosen = [], 0, False
    for line in reports.stdout:
        if not re.match(r" *\d+\.\d+ ", line):
            continue
        now = float(line.split()[0])
        if now - last > 0.06:
            bursts.append(now)
            chosen = long_pause_follows(bursts)
        if chosen:
            break
        last = now
    adb("shell", "kill", pid)
    reports.kill()
    print("Play services ended", "between two reports" if chosen else "at any moment", flush=True)


def long_pause_follows(bursts):
    """One a second, or two of which the second came soon after the first."""
    second = lambda pause: 0.93 < pause < 1.07
    pauses = [bursts[-1] - b for b in bursts[-3:-1]]
    return bool(pauses) and (second(pauses[-1]) or second(pauses[0]) and pauses[-1] < 0.5)


def line_at_me(colour):
    at, middle = nearest(colour)
    needs("the line is on the map", bool(at), f"{at}, middle {middle}")
    return at


def press(at, long=False):
    x, y = map(str, at)
    adb("shell", "input", *(["swipe", x, y, x, y, "3000"] if long else ["tap", x, y]))
    time.sleep(3)


def close_keyboard():
    up = "mInputShown=true" in adb("shell", "dumpsys", "input_method")
    if up:
        adb("shell", "input", "keyevent", "KEYCODE_BACK")
        time.sleep(2)
    print("the keyboard was", "closed" if up else "not up", flush=True)
    return up


def undo_button():
    """Where the message at the bottom has its button. Reading the screen takes seconds here and
    often misses the message, which goes after eight."""
    width, height = map(int, re.findall(r"\d+", adb("shell", "wm", "size"))[-2:])
    return round(width - 59 * dp()), round(height - 131 * dp())


def dp():
    return int(re.findall(r"\d+", adb("shell", "wm", "density"))[-1]) / 160


def metres(a, b):
    north = (a[0] - b[0]) * 111320
    return math.hypot(north, (a[1] - b[1]) * 111320 * math.cos(math.radians(a[0])))


def book():
    text = stored("SELECT v FROM kv WHERE k = 'routes'")
    return json.loads(text) if text else {}


def goal():
    """Where the route on the map ends."""
    route = book().get("following")
    return route and (route["stops"][-1]["lat"], route["stops"][-1]["lon"])


def route_to(piste, place, name):
    """Taps the piste where I am, and asks for a route from the valley to there."""
    at = line_at_me(RED)
    skier.bottom = BOTTOM
    time.sleep(15)
    press(at)
    shoot(f"{name}0-piste")
    check("a tap on the piste tells its name", bool(find(f"(?<!-){piste}", 10)))
    tap("^Route here$")
    time.sleep(6)
    shoot(f"{name}1-route")
    end = goal()
    needs("there is a route", bool(end))
    off = metres(end, place)
    check("it ends where the finger was", off < 150, f"{off:.0f} m away")
    return end


server, jonas, code, lena = open_group(PHONE)
try:
    become_root()
    keep_log()
    # A frame can take a second here. A tap must not count as a long press meanwhile.
    adb("shell", "settings", "put", "secure", "long_press_timeout", "2000")
    install()
    for p in ("ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION", "POST_NOTIFICATIONS"):
        adb("shell", "pm", "grant", APP, f"android.permission.{p}")
    skier = Skier()
    skier.moving = False
    skier.start()
    open_app()
    find("With friends", 60)
    join(PHONE, code)
    tap("^Up to red$")
    tap("^Later$")
    time.sleep(3)
    # Both take room from the map.
    tap("^Later$", 5, needed=False)
    tap("^Not now$", 5, needed=False)
    needs("nothing lies over the map", bool(find("Go to my position")))
    time.sleep(20)  # the pistes have to be there

    print("\n== a route to the middle of a piste", flush=True)
    go_to(HALFWAY, "09-halfway")
    first = route_to("Familien-Talabfahrt", HALFWAY, "1")

    print("\n== another piste instead", flush=True)
    restart_play_services()  # the map has to find me again afterwards
    go_to(ANOTHER, "12-another")
    second = route_to("Talabfahrt", ANOTHER, "2")
    check("the new route takes the place of the old one without a question", second != first)

    print("\n== removing it", flush=True)
    go_to(BOTTOM, "13-in-the-valley")
    undo = undo_button()
    tap("^Remove route$")
    shoot("14-removed")
    check("a tap on the cross removes it", not goal())
    press(undo)
    check("and it can be brought back", goal() == second)
    press(line_at_me(YELLOW), long=True)
    shoot("15-long-press")
    check("a long press only asks", goal() == second)
    tap("^Remove route$")
    check("and then removes it", not goal())
    shoot("16-removed")

    print("\n== a place of my own", flush=True)
    go_to(HALFWAY, "19-halfway")
    x, y = line_at_me(RED)
    press((x + 150, y), long=True)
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
    go_to(BOTTOM, "22-new-start")
    tap("^Search")
    # With the keyboard up, Android sometimes does not let the screen be read.
    seen = find("My place", 15) or close_keyboard() and find("My place", 15)
    check("the search shows it after a new start", bool(seen))
    shoot("23-search")
    tap("My place")
    tap("^Route here$")
    time.sleep(8)
    shoot("24-route-to-it")
    check("a route leads there", bool(goal()))
    check("no crash", f"Process: {APP}" not in adb("logcat", "-d", "-b", "crash"))
finally:
    server.kill()
    explain_failure()
print("\nFAILED: " + "; ".join(failed) if failed else "\nAll steps worked")
sys.exit(bool(failed))
