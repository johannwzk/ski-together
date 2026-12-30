#!/usr/bin/env python3
"""Checks on an emulator that messages and a call for help leave the phone: with
one tap, only when held, and by themselves once there is reception again, also
after the server has started again and after the end of the ski times.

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


def take_back():
    for _ in range(3):
        if tap("I.m fine again", 5, needed=False):
            break
        adb("shell", "input", "swipe", "500", "1700", "500", "900", "300")
    arrives("it can be taken back", time.time(), 15, lambda m: not m.get("help"))


def state():
    return stored("SELECT state FROM sessions ORDER BY key DESC LIMIT 1")


def ski_times_end_now():
    """As if the recording had been started by ski times that are over in this minute."""
    day, hour, minute = adb("shell", "date '+%F %H %M'").split()
    times = json.dumps({"from": 0, "to": int(hour) * 60 + int(minute), "days": [1, 2, 3, 4, 5, 6, 7], "lastDay": day})
    db = f"/data/data/{APP}/files/ski.db"
    print(shell_sql(db, f"REPLACE INTO kv VALUES('skiTimes', '{times}'); "
                        "REPLACE INTO kv SELECT 'skiTimes.session', '\"' || id || '\"' FROM sessions ORDER BY key DESC LIMIT 1;"
                        "SELECT * FROM kv WHERE k LIKE 'skiTimes%';"), flush=True)


def shell_sql(db, sql):
    done = subprocess.run(["adb", "shell", "sqlite3", db], input=sql.encode(), capture_output=True, timeout=30)
    return (done.stdout + done.stderr).decode()


network = Network()
network.start()
server, jonas, code, lena = open_group(PROXY)
try:
    become_root()
    install()
    skier = Skier()
    skier.start()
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
    tap("I need help|Call for help")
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

    print("\n== the server starts again", flush=True)
    swipe_away()
    adb("shell", "input", "keyevent", "KEYCODE_SLEEP")
    time.sleep(60)
    server.kill()
    server.wait()
    server = start_server(PROXY, server.data)
    again = mine().get("help") or {}
    print("what it still knows:", again, flush=True)
    check("it has lost the place, but not the call", again.get("id") == help.get("id") and "lat" not in again, again)
    arrives("the phone sends the place again", time.time(), 90, lambda m: near(m.get("help") or {}))
    check("it is the same call", (mine().get("help") or {}).get("id") == help.get("id"))
    wake_up()
    open_app()
    tap("You have called for help", 30)
    take_back()
    shoot("15-fine-again")

    print("\n== the ski times end while a call is not sent", flush=True)
    swipe_away()
    open_app()
    tap("^Together")
    tap("Tell your friends")
    tap("I need help|Call for help")
    skier.moving = False
    stands = int(adb("shell", "date", "+%s"))
    ski_times_end_now()
    flight_mode(True)
    time.sleep(5)
    press("Hold to call for help", 2500)
    check("says that it is not sent yet", bool(find("Not sent yet", 10)))
    swipe_away()
    adb("shell", "input", "keyevent", "KEYCODE_SLEEP")
    move_clock(75)
    time.sleep(130)  # it looks once a minute
    check("goes on recording", state() not in ("finished", None), state())
    flight_mode(False)
    arrives("goes out by itself", wait_for_network(), 40, lambda m: near(m.get("help") or {}))
    wake_up()
    open_app()
    tap("You have called for help", 30)
    take_back()
    over = time.time()
    while state() != "finished" and time.time() < over + 90:
        time.sleep(3)
    check("then the recording ends by itself", state() == "finished", f"after {time.time() - over:.0f} s: {state()}")
    end = (stored("SELECT end FROM sessions ORDER BY key DESC LIMIT 1") or 0) / 1000
    check("without the time standing around", abs(end - stands) < 300, f"{end - stands:.0f} s after the last move")

    seconds = time.time() - begin
    points = (stored("SELECT count(*) FROM points") or 0) - recorded
    check("recorded all the while", points > seconds * 0.4, f"{points} points in {seconds:.0f} s")
    check("no crash", f"Process: {APP}" not in adb("logcat", "-d", "-b", "crash"))
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    server.kill()
print("\nFAILED: " + "; ".join(failed) if failed else "\nAll steps worked")
sys.exit(bool(failed))
