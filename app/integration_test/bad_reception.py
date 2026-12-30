#!/usr/bin/env python3
"""Checks on an emulator what happens on a mountain with bad reception: none at
all, a server that does not answer, and a network that is slow and loses a lot.

Usage: bad_reception.py <apk> <server binary> <folder for pictures>
"""
import json, re, subprocess, sys, time

from emulator import *

BACK_WITHIN = 30


def points():
    return stored("SELECT count(*) FROM points") or 0


def records(what, seconds):
    before = points()
    time.sleep(seconds)
    new = points() - before
    check(f"records {what}", new >= seconds * 0.5, f"{new} points in {seconds} s")


def position_time():
    """When the others last heard where the phone is."""
    members = api("GET", "/api/group", token=token)["members"]
    return next(((m.get("position") or {}).get("time", 0) / 1000 for m in members if m["name"] == "Alex"), 0)


def comes_back(after, begin):
    """Waits until the others see the phone and the phone sees the others."""
    own = friends = None
    while time.time() < begin + 90 and not (own and friends):
        if not own and position_time() > begin:
            own = time.time() - begin
        if not friends and network.live_at > begin:
            friends = time.time() - begin
        time.sleep(0.5)
    for who, seconds in (("the others see me", own), ("I see the others", friends)):
        check(f"{who} again {after}", bool(seconds) and seconds <= BACK_WITHIN, f"after {seconds or 99:.0f} s")
    time.sleep(max(0, begin + 60 - time.time()))
    calm(f"in the minute {after}", begin, 25)
    # In words of the screen, not only of the network.
    seen = " ".join(map(words, nodes()))
    check(f"the screen says so {after}", "Lena" in seen and "No connection" not in seen)


def pull_up_panel():
    name = find("^Ski day in See$", 5)
    if name:
        x, y = name
        adb("shell", "input", "swipe", *map(str, (x, y, x, y // 3, 400)))
        time.sleep(1.5)


def keep_map(name):
    """Takes the offer to keep the background map, and waits for the download."""
    offered, end = None, time.time() + 90
    while not offered and time.time() < end:
        pull_up_panel()  # the offer is below the friends
        offered = find(f"Save map of {name}", 10)
    check(f"offers to keep the map of {name}", bool(offered))
    shoot(f"10-offer-{name}")
    print([words(n) for n in nodes() if "Works offline" in words(n)])
    tap("^Save$")
    shoot(f"11-saving-{name}")
    begin = time.time()
    while time.time() < begin + 300:
        state = json.loads(stored("SELECT v FROM kv WHERE k = 'offlineMap'", "ski-phone.db") or "{}")
        area = (state.get("kept") or {}).get("area", {})
        if name in area.get("name", ""):
            break
        time.sleep(3)
    check(f"keeps the map of {name}", name in area.get("name", ""), f"{area} after {time.time() - begin:.0f} s")
    for what, query in (
        ("tiles", "SELECT z, count(*), sum(length(data)) FROM tiles t JOIN region_tiles r ON r.tile_id = t.id GROUP BY z"),
        ("the rest", "SELECT kind, count(*), sum(length(data)) FROM resources s JOIN region_resources r ON r.resource_id = s.id GROUP BY kind"),
    ):
        print(f"{what} (which, how many, bytes):", rows("mbgl-offline.db", query), flush=True)


def calm(when, begin, most):
    seen = network.since(begin)
    kinds = {r: seen.count(r) for r in sorted(set(seen))}
    check(f"few requests {when}", len(seen) <= most, f"{len(seen)}: {kinds}")


network = Network()
network.start()
server, token, code, _ = open_group(PROXY)
try:
    become_root()
    install()
    Skier().start()
    open_app()
    find("With friends", 60)
    join(PROXY, code)
    start_recording()
    records("with good reception", 20)
    keep_map("See")
    shoot("20-online")

    print("\n== no reception", flush=True)
    flight_mode(True)
    time.sleep(5)
    adb("shell", "am", "force-stop", APP)
    open_app()
    check("starts without reception", bool(find("Pause|Start", 60)))
    tap("^Together")
    check("friends stay visible", bool(find("Lena", 10)))
    check("says that there is no connection", bool(find("No connection", 20)))
    shoot("21-offline-cold-start")
    records("without reception", 30)
    # A part of the map not looked at before. Not from a button, which would turn the page.
    for _ in range(3):
        adb("shell", "input", "swipe", "650", "600", "50", "600", "300")
        time.sleep(4)
        # A slow emulator may take it for a long press, which asks about a meeting point.
        if not find("Meet at this place", 1):
            break
        adb("shell", "input", "keyevent", "KEYCODE_BACK")
        time.sleep(2)
    shoot("22-offline-moved")
    tap("Lena", needed=False)
    time.sleep(3)
    shoot("23-offline-friend")
    flight_mode(False)
    comes_back("after no reception", wait_for_network())
    shoot("24-back")

    print("\n== a server that does not answer", flush=True)
    network.mode = "silent"
    begin = time.time()
    time.sleep(100)
    calm("while nobody answers", begin, 30)
    shoot("25-no-answer")
    network.mode = "good"
    comes_back("after no answers", time.time())

    print("\n== slow and losing a lot", flush=True)
    network.mode = "slow"
    # The same for everything from the internet, as far as the machine allows it.
    subprocess.run("sudo tc qdisc add dev eth0 root netem delay 600ms 200ms loss 15%", shell=True)
    begin, ages = time.time(), []
    before = points()
    while time.time() < begin + 120:
        time.sleep(5)
        ages.append(time.time() - position_time())
    check("records on a slow network", points() - before >= 60, f"{points() - before} points in 120 s")
    ages.sort()
    check("the others mostly know where I am", ages[len(ages) // 2] <= 30, f"typically {ages[len(ages) // 2]:.0f} s old, at worst {ages[-1]:.0f} s")
    calm("on a slow network", begin, 45)
    shoot("26-slow")
    subprocess.run("sudo tc qdisc del dev eth0 root", shell=True)
    network.mode = "good"
    comes_back("after a slow network", time.time())
    shoot("27-end")

    print("\n== another ski area", flush=True)
    # One of the largest there are, so what a download may weigh is checked too.
    Skier.bottom, Skier.top = (45.3967, 6.5656, 1450), (45.4148, 6.6010, 2400)
    tap("^Back$", 5, needed=False)
    tap("Go to my position", 5)
    keep_map("Les Trois Vall")

    check("no crash", f"Process: {APP}" not in adb("logcat", "-d", "-b", "crash"))
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    server.kill()
print("\nFAILED: " + "; ".join(failed) if failed else "\nAll steps worked")
sys.exit(bool(failed))
