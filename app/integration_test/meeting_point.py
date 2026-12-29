#!/usr/bin/env python3
"""Checks on an emulator that a phone with a dark screen tells about a meeting
point: how soon, how often, and what asking for it costs.

Usage: meeting_point.py <apk> <server binary> <folder for pictures>
"""
import random, re, subprocess, sys, time

from emulator import *

NOTICE = 7354
PLACES = [("Gratli", 47.0735, 10.4766), ("Medrigalm", 47.0772, 10.4712), ("Bergstation", 47.0734, 10.4768)]


def notice():
    """Title, text and channel of the notice on the phone."""
    dump = adb("shell", "dumpsys", "notification", "--noredact")
    record = re.search(rf"NotificationRecord\([^\n]*pkg={APP}[^\n]*id={NOTICE}.*?(?=\n    NotificationRecord|\n  \n|\Z)", dump, re.S)
    if not record:
        return None
    return tuple((re.search(p, record[0]) or ["", ""])[1] for p in (
        r"android\.title=\S+ \((.*?)\)\n", r"android\.text=\S+ \((.*?)\)\n", r"channel=(\w+)"))


def shown():
    """How often the notice was put up since the start."""
    return len(re.findall(rf"notification_enqueue.*{APP},{NOTICE},", adb("logcat", "-d", "-b", "events")))


def told(what, begin, title, most):
    while time.time() < begin + 100:
        now = notice()
        if now and re.search(title, now[0]):
            break
        time.sleep(0.5)
    seconds = time.time() - begin
    check(what, bool(now) and bool(re.search(title, now[0])) and seconds <= most, f"after {seconds:.0f} s: {now}")
    return seconds


def meet(place):
    label, lat, lon = place
    api("PUT", "/api/meet", {"lat": lat, "lon": lon, "label": label}, token=lena)
    return time.time()


def tap_notice(place, what):
    adb("shell", "input", "keyevent", "KEYCODE_WAKEUP")
    adb("shell", "wm", "dismiss-keyguard")
    time.sleep(3)
    adb("shell", "input", "keyevent", "KEYCODE_HOME")
    for _ in range(3):  # going home may close it again
        time.sleep(3)
        adb("shell", "cmd", "statusbar", "expand-notifications")
        if find(f"meet at {place}", 5):
            break
    shoot(f"30-notice-{place}")
    tap(f"Lena: .*meet at {place}")
    time.sleep(4)
    shoot(f"31-after-tapping-{place}")
    seen = " | ".join(map(words, nodes()))
    check(f"{what} shows the meeting point", place in seen and "How long it takes" in seen, seen)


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
        delays.append(told("tells " + ("that it moved" if i else "about the meeting point"), meet(place),
                           f"^Lena: {'now ' if i else ''}meet at {place[0]}$", 50))
        time.sleep(random.uniform(3, 30))
    check("tells each once", shown() == 6, f"{shown()} times")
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
    meet(PLACES[0])
    time.sleep(60)
    api("DELETE", "/api/meet", token=lena)
    meet(PLACES[1])
    flight_mode(False)
    told("tells it once there is reception again", wait_for_network(), "Medrigalm", 50)
    time.sleep(70)
    check("and once", shown() == 7, f"{shown()} times")

    tap_notice("Medrigalm", "tapping it")
    swipe_away()
    told("tells after the app was swiped away", meet(PLACES[2]), "Bergstation", 50)
    tap_notice("Bergstation", "starting the app from it")
    adb("shell", "input", "keyevent", "KEYCODE_HOME")
    adb("shell", "input", "keyevent", "KEYCODE_SLEEP")
    time.sleep(20)
    api("DELETE", "/api/meet", token=lena)
    told("tells quietly that it is cancelled", time.time(), "^Meeting point cancelled$", 60)
    now = notice()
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
