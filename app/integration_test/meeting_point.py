#!/usr/bin/env python3
"""Checks on an emulator that a phone with a dark screen tells about a meeting
point: how soon, how often, and what asking for it costs.

Usage: meeting_point.py <apk> <server binary> <folder for pictures>
"""
import random, re, subprocess, sys, time

from emulator import *

NOTICE = 7354
PLACES = [("Gratli", 47.0735, 10.4766), ("Medrigalm", 47.0772, 10.4712), ("Bergstation", 47.0734, 10.4768)]


def meet(place):
    label, lat, lon = place
    api("PUT", "/api/meet", {"lat": lat, "lon": lon, "label": label}, token=lena)
    return time.time()


def tap_meet(place, what):
    tap_notice(f"Lena: .*meet at {place}", place)
    find("How long it takes")
    seen = " | ".join(map(words, nodes()))
    check(f"{what} shows the meeting point", place in seen and "How long it takes" in seen, seen)
    check("and leaves no notice behind", not notice(NOTICE) and not notice(NOTICE, "bundle"))


network = Network()
network.start()
server, token, code, lena = open_group(PROXY)
try:
    become_root()
    install()
    Skier().start()
    open_app()
    find("With friends", 60)
    join(PROXY, code)
    start_recording()
    tap("My day")
    adb("shell", "input", "keyevent", "KEYCODE_SLEEP")
    time.sleep(30)
    print(re.findall(r"mWakefulness=\w+", adb("shell", "dumpsys", "power")))

    begin, before = time.time(), dict(network.bytes)
    delays = []
    for i in range(6):
        place = PLACES[i % len(PLACES)]
        delays.append(told(NOTICE, "tells " + ("that it moved" if i else "about the meeting point"), meet(place),
                           f"^Lena: {'now ' if i else ''}meet at {place[0]}$", 50))
        time.sleep(random.uniform(3, 30))
    check("tells each once", shown(NOTICE) == 6, f"{shown(NOTICE)} times")
    print(f"delays: {sorted(round(d) for d in delays)} s")
    time.sleep(max(0, begin + 180 - time.time()))
    hour = 3600 / (time.time() - begin)
    for request in sorted(network.bytes):
        n = sum(r == request for r in network.since(begin))
        size = network.bytes[request] - before.get(request, 0)
        print(f"{request}: {n * hour:.0f} an hour, {size * hour / 1000:.0f} kB an hour, {size / max(n, 1):.0f} bytes each")
    dump = adb("shell", "dumpsys", "notification", "--noredact")
    print("\n".join(sorted({c for c in re.findall(r"NotificationChannel\{[^\n]*", dump) if "mId='meet" in c})))

    print("\n== no reception for a minute", flush=True)
    flight_mode(True)
    # The connection lives on for about a second.
    time.sleep(5)
    meet(PLACES[0])
    time.sleep(60)
    api("DELETE", "/api/meet", token=lena)
    meet(PLACES[1])
    flight_mode(False)
    told(NOTICE, "tells it once there is reception again", wait_for_network(), "Medrigalm", 50)
    time.sleep(70)
    check("and once", shown(NOTICE) == 7, f"{shown(NOTICE)} times")

    tap_meet("Medrigalm", "tapping it")
    swipe_away()
    told(NOTICE, "tells after the app was swiped away", meet(PLACES[2]), "Bergstation", 50)
    tap_meet("Bergstation", "starting the app from it")
    screen_off()
    api("DELETE", "/api/meet", token=lena)
    told(NOTICE, "tells quietly that it is cancelled", time.time(), "^Meeting point cancelled$", 60)
    now = notice(NOTICE)
    check("on the quiet channel", bool(now) and now[2] == "meetCancelled")
    check("no crash", f"Process: {APP}" not in adb("logcat", "-d", "-b", "crash"))
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    with open(f"{OUT}/notifications.txt", "w") as f:
        f.write(adb("shell", "dumpsys", "notification", "--noredact"))
    server.kill()
print("\nFAILED: " + "; ".join(failed) if failed else "\nAll steps worked")
sys.exit(bool(failed))
