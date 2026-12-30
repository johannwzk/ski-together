#!/usr/bin/env python3
"""Checks on an emulator that a call for help without a recording goes out and stays
up to date with the app swiped away, or killed, and that nothing is recorded.

Usage: help_alone.py <apk> <server binary> <folder for pictures>
"""
import sys, time

from emulator import *

SERVICE, INTERRUPTED = 7350, 7351


def mine():
    """What the group knows of the phone."""
    return next(m for m in api("GET", "/api/group", token=jonas)["members"] if m["name"] == "Alex")


def arrives(what, begin, most, right):
    """Waits until [right] says so about what the group knows."""
    while not (ok := right(mine())) and time.time() < begin + most:
        time.sleep(0.5)
    check(what, ok, f"after {time.time() - begin:.0f} s: {({k: mine().get(k) for k in ('help', 'position')})}")


def near(place):
    return bool(place) and 47.07 < place.get("lat", 0) < 47.09 and 10.46 < place.get("lon", 0) < 10.48


def called(m):
    return near(m.get("help") or {})


def seen_since(phone_time):
    """Whether friends know where the phone was after that, as it counts the time."""
    return lambda m: near(m.get("position") or {}) and m["position"]["time"] / 1000 > phone_time


def phone_time():
    return int(adb("shell", "date", "+%s"))


def title(id=SERVICE):
    return (notice(id) or ("",))[0]


def says(what, begin, most, pattern, id=SERVICE):
    while not (ok := bool(re.search(pattern, title(id)))) and time.time() < begin + most:
        time.sleep(1)
    check(what, ok, f"after {time.time() - begin:.0f} s: {notice(id)}")


def grant(*permissions):
    for p in permissions:
        print(p, adb("shell", "pm", "grant", APP, f"android.permission.{p}"), flush=True)


def pid():
    return adb("shell", "pidof", APP).strip()


def kill():
    old = pid()
    print("process", old, adb("shell", "kill", "-9", old), flush=True)
    return old


def recorded():
    return stored("SELECT count(*) FROM sessions"), stored("SELECT count(*) FROM points")


def hold_button():
    """Opens the help page. Where the button is."""
    open_app()
    tap("^Together")
    tap("Tell your friends")
    tap("^Call for help$")
    find("North 47", 20)
    at = find("Hold to call for help", 5)
    for _ in range(3):
        if at:
            break
        adb("shell", "input", "swipe", "500", "1700", "500", "900", "300")
        time.sleep(1)
        at = find("Hold to call for help", 5)
    return at or (500, 1500)


def call_in_flight_mode(name):
    """Calls for help without reception, and puts the phone away."""
    x, y = hold_button()
    flight_mode(True)
    time.sleep(5)
    adb("shell", "input", "swipe", *map(str, (x, y, x, y)), "2500")
    check("the page says that it is not sent yet", bool(find("Not sent yet", 10)))
    says("and so does the notice", time.time(), 15, "not sent yet")
    time.sleep(3)
    page = " | ".join(words(n) for n in nodes())
    check("nobody has to keep the app open", bool(page) and "Keep the app open" not in page, page)
    shoot(name)
    swipe_away()
    adb("shell", "input", "keyevent", "KEYCODE_SLEEP")


def call_and_lock():
    """Calls for help and locks the phone in the same moment."""
    x, y = hold_button()
    # The button takes 1.5 s. In one go, as each call of adb takes its time.
    adb("shell", f"input swipe {x} {y} {x} {y} 1800; input keyevent KEYCODE_SLEEP")
    begin = time.time()
    says("the service is there at once", begin, 4, "Call for help")
    dark = re.search(r"mWakefulness=(\w+)", adb("shell", "dumpsys", "power"))
    check("and the screen is off", dark and dark[1] != "Awake", dark and dark[1])
    arrives("the call goes out", begin, 30, called)


def leads_to_help(what, pattern, name):
    tap_notice(pattern, name)
    check(what, bool(find("^Call 112", 15)))
    shoot(f"31-{name}")


def take_back():
    wake_up()
    open_app()
    if not find("I.m fine again", 5):
        tap("You have called for help", 30)
    for _ in range(3):
        if tap("I.m fine again", 5, needed=False):
            break
        adb("shell", "input", "swipe", "500", "1700", "500", "900", "300")
    begin = time.time()
    arrives("it can be taken back", begin, 15, lambda m: not m.get("help"))
    while notice(SERVICE) and time.time() < begin + 20:
        time.sleep(1)
    check("then nothing runs any more", not notice(SERVICE), notice(SERVICE))
    adb("shell", "input", "keyevent", "KEYCODE_BACK")


network = Network()
network.start()
server, jonas, code, lena = open_group(PROXY)
try:
    become_root()
    install()
    # As somebody has it who has looked at the map, but never recorded.
    grant("ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION", "POST_NOTIFICATIONS")
    Skier().start()
    open_app()
    find("With friends", 60)
    join(PROXY, code)
    swipe_away()
    check("nothing runs without a call", not notice(SERVICE), notice(SERVICE))

    print("\n== the app is swiped away", flush=True)
    call_in_flight_mode("10-not-sent")
    time.sleep(30)
    check("nobody knows without reception", not mine().get("help"))
    check("the notice stays", "not sent yet" in title(), notice(SERVICE))
    flight_mode(False)
    back, since = wait_for_network(), phone_time()
    arrives("goes out by itself, with the place", back, 40, called)
    says("the notice says when", time.time(), 25, r"sent at \d+:\d\d")
    arrives("friends see where I am", back, 200, seen_since(since))
    since = phone_time()
    arrives("and again later", time.time(), 200, seen_since(since + 60))
    check("nothing is recorded", recorded() == (0, 0), recorded())

    print("\n== the notice leads to the help page", flush=True)
    sent = "Call for help sent at"
    leads_to_help("with the app closed", sent, "closed")
    check("the page says that it was sent", bool(find("Sent at", 10)))
    leads_to_help("with that page open", sent, "open")
    adb("shell", "input", "keyevent", "KEYCODE_BACK")
    time.sleep(2)
    check("which is there only once", tap("^History", 10))
    leads_to_help("from another page", sent, "history")

    print("\n== a recording takes over", flush=True)
    swipe_away()
    open_app()
    tap("^My day")
    start_recording()
    says("the notice is the one of the recording", time.time(), 30, "^(Recording|No GPS|On a lift|~)")
    time.sleep(30)
    points = recorded()[1]
    check("points are stored", points >= 20, points)
    check("the call is still out", called(mine()))
    tap("^Stop$")
    tap("^End and save$")
    says("after the day the call goes on", time.time(), 30, "sent at")
    swipe_away()
    points, since = recorded(), phone_time()
    arrives("also where I am", time.time(), 200, seen_since(since + 5))
    check("and no longer records", recorded() == points, f"{points} {recorded()}")
    take_back()

    print("\n== the phone is locked right after the call", flush=True)
    for _ in range(3):
        call_and_lock()
        take_back()

    print("\n== the phone kills the app", flush=True)
    grant("ACCESS_BACKGROUND_LOCATION")
    swipe_away()
    call_in_flight_mode("12-not-sent")
    time.sleep(5)
    old = kill()
    begin = time.time()
    while pid() in ("", old) and time.time() < begin + 60:
        time.sleep(1)
    time.sleep(10)
    check("the service is back by itself", "not sent yet" in title(), f"{pid()} {notice(SERVICE)}")
    flight_mode(False)
    arrives("the call goes out", wait_for_network(), 40, called)
    says("the notice says when", time.time(), 25, "sent at")

    print("\n== and may not start it again", flush=True)
    adb("shell", "pm", "revoke", APP, "android.permission.ACCESS_BACKGROUND_LOCATION")
    time.sleep(3)
    if pid():  # taking a permission away ends the app on most versions
        kill()
    says("a notice says that the call was interrupted", time.time(), 60, "call for help was interrupted", INTERRUPTED)
    leads_to_help("it leads to the help page", "call for help was interrupted", "interrupted")
    says("opening the app is enough", time.time(), 30, "sent at")
    check("the other notice is gone", not notice(INTERRUPTED), notice(INTERRUPTED))
    since = phone_time()
    swipe_away()
    arrives("friends see where I am", time.time(), 200, seen_since(since))
    take_back()
    check("no other day was recorded", recorded()[0] == 1, recorded())
    check("no crash", f"Process: {APP}" not in adb("logcat", "-d", "-b", "crash"))
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    server.kill()
print("\nFAILED: " + "; ".join(failed) if failed else "\nAll steps worked")
sys.exit(bool(failed))
