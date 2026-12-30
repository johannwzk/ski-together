#!/usr/bin/env python3
"""Cuts, splits and joins a day by hand, and takes it back. After each step the points in the
database are compared: none is ever lost, and the other days stay as they are.

Usage: edit_day.py <apk> <folder for pictures>
"""
import datetime, sqlite3, sys, time

from days import *
from phone import box

APK, OUT = sys.argv[1:3]
phone = SkiPhone(OUT)
check = phone.check


def shown():
    """The points of each day a person sees, in the order of the days."""
    db = sqlite3.connect(pull_database())
    return [db.execute("SELECT t, lat, lon, ele FROM points WHERE session = ? AND hidden = 0 ORDER BY i", (key,)).fetchall()
            for key, in db.execute("SELECT key FROM sessions WHERE state = 'finished' ORDER BY start")]


def at(hour, minute):
    return datetime.datetime(2026, 2, 5, hour, minute, tzinfo=datetime.timezone.utc).timestamp() * 1000


def menu(item):
    for text in ("More", "Edit", item):
        phone.tap(f"^{text}$")


def result(what, expected):
    time.sleep(2)
    now = shown()
    check(f"{what}: {[len(d) for d in now]} points", now == expected)


def steps(button, count):
    node = phone.find(button)
    if node is None:
        return phone.failed.append(f"no button: {button}")
    for _ in range(count):
        phone.touch(node)


phone.wait_until_ready()
try:
    adb("install", APK, check=True)
    phone.just_me()
    phone.import_days()
    *others, day = shown()
    whole = [*others, day]

    print("--- cut", flush=True)
    phone.tap("Day 5")
    menu("Cut start or end")
    phone.expect("Whole recording|^Save$", "the page to cut did not open")
    steps("^Start: one minute later$", 5)
    phone.expect("9:05", "five taps are not five minutes")
    steps("^End: one minute earlier$", 3)
    phone.expect("9:41", "three taps are not three minutes")
    phone.shoot("cut")
    phone.tap("^Save$")
    # Only a picture of "Saved": reading the screen waits for the map, and may take longer than it stays.
    phone.shoot("cut-done")
    phone.expect("^More$", "not back at the day")
    result("cut", [*others, [p for p in day if at(9, 5) <= p[0] <= at(9, 41)]])
    menu("Cut start or end")
    phone.tap("^Whole recording$")
    phone.shoot("whole")
    phone.tap("^Save$")
    result("whole again", whole)

    print("--- split", flush=True)
    menu("Split in two")
    phone.expect("^Split here$", "the page to split did not open")
    steps("one minute later$", 2)
    phone.shoot("split")
    phone.tap("^Split here$")
    phone.tap("^Undo$", 6)
    result("split and undone", whole)
    phone.tap("Day 5")
    menu("Split in two")
    node = phone.find("^Split here$")
    if node is not None:
        # Pulls the handle over the altitudes to the first third.
        y = box(phone.find("^Second part starts at"))[3] + 200
        shell(f"input swipe 540 {y} 400 {y} 600")
        time.sleep(1)
        phone.shoot("split-pulled")
    phone.tap("^Split here$")
    phone.expect("two days now", "not said that it is split", 5)
    phone.shoot("split-done")
    time.sleep(2)
    now = shown()
    check(f"split: {[len(d) for d in now]} points", now[:-2] == others and len(now) == 4 and now[2] + now[3] == day)
    check("at the first third", 0.2 < len(now[2]) / len(day) < 0.45)

    print("--- join", flush=True)
    phone.tap("Day 5")
    menu("Join with another")
    phone.shoot("join")
    phone.tap(r"\d:\d\d.* – .*\d:\d\d")
    phone.expect("one day now", "not said that it is joined", 5)
    result("joined", whole)
    phone.shoot("join-done")
    phone.tap("Day 5")
    time.sleep(4)
    phone.shoot("joined-day")
    shell(f"am force-stop {APP}")
    phone.open_app()
    phone.tap("^History")
    phone.expect("Day 5", "the day is not shown after closing the app")
    result("after closing the app", whole)
finally:
    failed = phone.finish()
sys.exit(failed)
