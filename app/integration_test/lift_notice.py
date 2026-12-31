#!/usr/bin/env python3
"""Checks on an emulator with a dark screen what the recording's notice says: on
a lift the minutes to the top, which only go down and wait when the lift stands
still, and on skis the distance and the top speed. With pictures of the lock screen.

Usage: lift_notice.py <apk> <server binary> <folder for pictures>
"""
import re, sys, threading, time

from emulator import *

SERVICE = 7350
said = []  # (seconds since the start, title, text), each time it changes
begin = time.time()


def follow():
    while True:
        now = notice(SERVICE)
        if now and (not said or said[-1][1:] != now[:2]):
            said.append((round(time.time() - begin), *now[:2]))
            print("notice", said[-1], flush=True)
        time.sleep(3)


def wait(pattern, seconds):
    """What the notice says as soon as [pattern] fits, None if it never does."""
    end = time.time() + seconds
    while time.time() < end:
        if said and re.search(pattern, " | ".join(said[-1][1:])):
            return said[-1]
        time.sleep(1)
    return None


def lock_screen(name):
    adb("shell", "input", "keyevent", "KEYCODE_WAKEUP")
    time.sleep(2)
    shoot(name)
    text = [words(n) for n in nodes() if words(n)]
    adb("shell", "input", "keyevent", "KEYCODE_SLEEP")
    return text


def minutes(title):
    left = re.search(r"~(\d+) min to the top", title)
    return int(left[1]) if left else 0 if title == "Almost there" else None


server, _, code, _ = open_group(PHONE)
try:
    become_root()
    keep_log()
    install()
    for p in "ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION", "ACCESS_BACKGROUND_LOCATION", "POST_NOTIFICATIONS":
        adb("shell", "pm", "grant", APP, "android.permission." + p)
    adb("shell", "dumpsys", "deviceidle", "whitelist", "+" + APP)
    skier = Skier()
    skier.start()
    join(PHONE, code)
    start_recording()
    threading.Thread(target=follow, daemon=True).start()
    # The first ride may have begun before the recording.
    wait("km", 300)

    print("\n== on a lift, which stops for a while", flush=True)
    # An emulator has no lock screen by itself.
    print(adb("shell", "locksettings", "set-pin", "1234"), flush=True)
    screen_off()
    first = wait("min to the top", 300)
    check("tells the minutes to the top and the lift, nothing else",
          first and re.fullmatch(r"~\d+ min to the top", first[1]) and re.fullmatch(r"\D+", first[2]), first)
    # Off by itself: a phone that hides silent notices still has to show this one.
    print("silent ones:", adb("shell", "settings", "get", "secure", "lock_screen_show_silent_notifications"), flush=True)
    text = lock_screen("01-lock-screen-lift")
    check("the lock screen shows it", any("min to the top" in t for t in text), text)
    skier.moving = False
    time.sleep(35)  # the last seconds it moved may still be told
    before = said[-1]
    time.sleep(90)
    check("waits while the lift stands still", said[-1] == before, said[-3:])
    lock_screen("02-lock-screen-standing")
    skier.moving = True
    check("almost there", wait("^Almost there", 200), said[-3:])
    ride = said[said.index(first):]
    check("then the numbers of the day, two of them",
          wait(r"^Recording \| [\d.]+\s\w+ · max \d+\skm/h$", 90), said[-3:])

    print("\n== on skis", flush=True)
    text = lock_screen("03-lock-screen-skiing")
    check("the lock screen shows the numbers", any("· max" in t for t in text), text)
    steps = [m for _, title, _ in ride if (m := minutes(title)) is not None]
    check("the minutes only go down", len(steps) > 1 and steps == sorted(steps, reverse=True), steps)

    print("\n== a whole lap", flush=True)
    count, start = shown(SERVICE), time.time()
    time.sleep(280)
    count = shown(SERVICE) - count
    check("changes seldom", count <= 14, f"{count} times in {time.time() - start:.0f} s")
    gaps = [b[0] - a[0] for a, b in zip(said, said[1:]) if a[1] == b[1]]
    check("the numbers wait", all(g > 24 for g in gaps), gaps)
    channel = re.search(r"NotificationChannel\{[^}]*mId='recordingShown'[^}]*\}", adb("shell", "dumpsys", "notification"))
    print(channel and channel[0], flush=True)
    check("makes no sound and does not vibrate",
          channel and "mSound=null" in channel[0] and "mVibrationEnabled=false" in channel[0])
    check("everybody may see it on the lock screen", re.search(rf"id={SERVICE} .*?vis=PUBLIC", adb("shell", "dumpsys", "notification"), re.S))
finally:
    server.kill()
    explain_failure()
    print("\nsaid:", *said, sep="\n  ", flush=True)
    print("\nFAILED: " + "; ".join(failed) if failed else "\nall fine", flush=True)
sys.exit(bool(failed))
