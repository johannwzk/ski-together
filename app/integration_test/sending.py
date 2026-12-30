#!/usr/bin/env python3
"""Checks on an emulator that messages and a call for help leave the phone: with
one tap, only when held, and by themselves once there is reception again.

Usage: sending.py <apk> <server binary> <folder for pictures>
"""
import sys, time

from emulator import *


def mine():
    """What the group knows of the phone."""
    return next(m for m in api("GET", "/api/group", token=jonas)["members"] if m["name"] == "Alex")


def arrives(what, begin, most, right):
    """Waits until [right] says so about what the group knows."""
    while not (ok := right(mine())) and time.time() < begin + most:
        time.sleep(0.5)
    check(what, ok, f"after {time.time() - begin:.0f} s: {({k: mine().get(k) for k in ('message', 'help')})}")


def said(kind):
    return lambda m: (m.get("message") or {}).get("kind") == kind


def press(pattern, ms):
    """Holds a finger on something, further down on the page if need be."""
    at = find(pattern, 5)
    for _ in range(3):
        if at:
            break
        adb("shell", "input", "swipe", "500", "1700", "500", "900", "300")
        time.sleep(1)
        at = find(pattern, 5)
    if not at:
        failed.append(f"nothing to hold: {pattern}")
        return shoot(f"missing-{len(failed)}")
    adb("shell", "input", "swipe", *map(str, at + at), str(ms))


def near(place):
    """Between the two ends of the lift the skier uses, and not just anywhere."""
    return bool(place) and 47.07 < place.get("lat", 0) < 47.09 and 10.46 < place.get("lon", 0) < 10.48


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
    begin, recorded = time.time(), stored("SELECT count(*) FROM points") or 0

    print("\n== messages", flush=True)
    tap("^Together")
    for name, kind in (("Waiting for you", "waiting"), ("Come to me", "comeToMe")):
        tap("Tell your friends")
        shoot(f"10-messages-{kind}")
        sent = time.time()
        tap(f"^{name}$")
        arrives(f"one tap says: {name}", sent, 10, said(kind))
    check("with the place to come to", near(mine().get("message") or {}), mine().get("message"))
    check("I see what I said", bool(find("You: Come to me", 10)))
    shoot("11-said")
    tap("Take back")
    arrives("it can be taken back", time.time(), 10, lambda m: not m.get("message"))

    print("\n== help", flush=True)
    tap("Tell your friends")
    tap("^Call for help$")
    check("the numbers to call", bool(find("Call 140", 10)) and bool(find("Call 112", 2)))
    check("the position to read out", bool(find("North 47", 20)))
    shoot("12-help")
    press("Hold to call for help", 300)
    time.sleep(5)
    check("a short tap calls nobody", not mine().get("help"))
    flight_mode(True)
    time.sleep(5)
    called = time.time()
    press("Hold to call for help", 2500)
    check("says that it is not sent yet", bool(find("Not sent yet", 10)))
    shoot("13-not-sent")
    swipe_away()
    adb("shell", "input", "keyevent", "KEYCODE_SLEEP")
    time.sleep(30)
    check("nobody knows without reception", not mine().get("help"))
    flight_mode(False)
    arrives("goes out by itself, with the app swiped away", wait_for_network(), 40, lambda m: bool(m.get("help")))
    help = mine().get("help") or {}
    check("with the place", near(help), help)
    late = help.get("at", 0) / 1000 - called
    check("and the time it was called at", -5 < late < 15, f"{late:.0f} s off")

    wake_up()
    open_app()
    tap("You have called for help", 30)
    check("says that it was sent", bool(find("Sent at", 10)))
    api("PUT", "/api/me/message", {"kind": "onMyWay"}, token=lena)
    check("I see that Lena is coming", bool(find("Lena is on the way", 15)))
    shoot("14-sent")
    for _ in range(3):
        if tap("I.m fine again", 5, needed=False):
            break
        adb("shell", "input", "swipe", "500", "1700", "500", "900", "300")
    arrives("it can be taken back", time.time(), 15, lambda m: not m.get("help"))
    shoot("15-fine-again")

    seconds = time.time() - begin
    points = (stored("SELECT count(*) FROM points") or 0) - recorded
    check("recorded all the while", points > seconds * 0.5, f"{points} points in {seconds:.0f} s")
    check("no crash", f"Process: {APP}" not in adb("logcat", "-d", "-b", "crash"))
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    server.kill()
print("\nFAILED: " + "; ".join(failed) if failed else "\nAll steps worked")
sys.exit(bool(failed))
