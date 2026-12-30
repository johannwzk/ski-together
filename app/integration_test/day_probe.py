#!/usr/bin/env python3
"""Long invented days on the real map. Usage: day_probe.py <apk> <days> <out> <drag|replay|memory>"""
import json, os, re, subprocess, sys, time

from phone import Phone, adb, box, shell

APK, DAYS, OUT, PART = sys.argv[1:5]
APP = "io.github.johannwzk.skitogether"
LONG, SHORT = ["long-a", "long-b", "long-c"], "short-day"
phone = Phone(OUT)
info = {d: json.load(open(f"{DAYS}/{d}.json")) for d in LONG + [SHORT]}
memory = []


def mark(text):
    shell(f"log -t MARK '{text}'")


class Film:
    def __init__(self, name, seconds):
        self.name = name
        self.run = subprocess.Popen(["adb", "shell", f"screenrecord --size 720x1600 --bit-rate 8000000 --time-limit {seconds} /sdcard/{name}.mp4"])
        time.sleep(1.5)

    def end(self):
        self.run.wait(timeout=200)
        adb("pull", f"/sdcard/{self.name}.mp4", f"{OUT}/{self.name}.mp4")
        shell(f"rm /sdcard/{self.name}.mp4")


def weigh(name):
    text = shell(f"dumpsys meminfo {APP}")
    get = lambda key: int((re.search(rf"^\s*{key}:?\s+(\d+)", text, re.M) or [0, 0])[1]) // 1024
    memory.append({"at": name, "total": get("TOTAL PSS"), "native": get("Native Heap"),
                   "graphics": get("Graphics"), "java": get("Java Heap"), "private": get("Private Other")})
    print("memory", memory[-1], flush=True)


def bring(day):
    """Android may start the app's page again soon after the first boot (its colours are ready then);
    a file chosen at that moment is lost, so it is tried again."""
    adb("push", f"{DAYS}/{day}.gpx", f"/sdcard/Download/{day}.gpx", check=True)
    for _ in range(3):
        if phone.find("^Import", 5) is None:
            phone.tap("^History", 10, needed=False)
        if not phone.tap("^Import", 20, needed=False):
            continue
        time.sleep(2)
        if phone.find(f"^{day}", 4) is None:
            phone.tap("Show roots", needed=False)
            phone.tap("^Downloads?$", needed=False)
        mark(f"import {day}")
        phone.tap(f"^{day}", needed=False)
        phone.tap("(?i)^(select|open)$", 1, needed=False)
        if phone.find("1 day", 40) is not None:
            mark(f"imported {day}")
            phone.tap("^Done$")
            return
        print(f"{day}: once more", flush=True)
        phone.shoot(f"{day}-lost")
    phone.failed.append(f"{day} was not imported")


def day_row(day):
    """Scrolls until the whole row is above the navigation bar."""
    for turn in range(5):
        node = phone.find(day, 6)
        if node is not None and box(node)[3] < 2050:
            return node
        down = node is not None or turn < 2
        shell("input swipe 540 1700 540 1200 500" if down else "input swipe 540 1100 540 1700 500")
        time.sleep(1.5)
    return node


def open_day(day, film=None):
    node = day_row(day)
    if node is None:
        phone.shoot("missing")
        raise RuntimeError(f"no day {day}")
    x1, y1, x2, y2 = box(node)
    shot = Film(film, 14) if film else None
    mark(f"open {day}")
    shell(f"input tap {(x1 + x2) // 2} {(y1 + y2) // 2}")
    shot.end() if shot else time.sleep(8)


def slider():
    return box(phone.find("Moment on the map"))


def slide(name, a, b, ms, film=False, at=None):
    """Along the slider, from part [a] of it to part [b]."""
    x1, y1, x2, y2 = at or slider()
    inset = round(32 * (x2 - x1) / 411.4)
    x = lambda part: round(x1 + inset + part * (x2 - x1 - 2 * inset))
    shot = Film(name, ms // 1000 + 6) if film else None
    mark(f"begin {name}")
    shell(f"input swipe {x(a)} {(y1 + y2) // 2} {x(b)} {(y1 + y2) // 2} {ms}")
    mark(f"end {name}")
    shot.end() if shot else time.sleep(2.5)


def fast(name, film=False):
    at = slider()
    shot = Film(name, 13) if film else None
    for i in range(3):
        slide(f"{name}-{i}", 0.05 if i % 2 == 0 else 0.95, 0.95 if i % 2 == 0 else 0.05, 500, at=at)
    if shot:
        shot.end()


def drags(name, films):
    slide(f"{name}-slow", 0.02, 0.98, 9000)
    fast(f"{name}-fast")
    if films:
        slide(f"{name}-slow-film", 0.98, 0.02, 9000, film=True)
        fast(f"{name}-fast-film", film=True)


def drag_part():
    for day in (SHORT, "long-a"):
        open_day(day, f"{day}-first")
        phone.back()
        open_day(day, f"{day}-again")
        phone.shoot(f"{day}-page")
        drags(day, films=True)
        phone.shoot(f"{day}-after-drags")
        if day == SHORT:
            phone.back()
    # Still the page of the long day.
    phone.tap("Steepness")
    time.sleep(3)
    phone.shoot("steepness")
    film = Film("to-full", 9)
    mark("to full")
    phone.tap("Larger map")
    film.end()
    phone.shoot("full-screen")
    drags("full", films=False)
    phone.shoot("full-screen-after-drags")
    phone.back()
    time.sleep(3)
    phone.shoot("small-again")
    phone.tap("^Speed$")
    time.sleep(2)
    # Moved by hand: switching must leave the map where it is.
    slide("before-the-hand", 0.02, 0.5, 600)
    film = Film("pan", 12)
    mark("by hand")
    shell("input swipe 540 700 760 560 1500")
    shell("input swipe 760 560 500 660 1500")
    mark("flung")
    shell("input swipe 540 700 700 600 150")
    film.end()
    mark("switch colours")
    phone.tap("Steepness")
    phone.tap("^Speed$")
    time.sleep(2)
    phone.shoot("moved-by-hand")
    mark("zoom")
    # A tap, then a quick drag upwards on the second touch would need two calls; two taps zoom.
    film = Film("zoom", 9)
    for _ in range(2):
        shell("input tap 540 700 & input tap 540 700; wait")
        time.sleep(2)
    film.end()
    phone.shoot("zoomed")
    slide("zoomed-slow", 0.3, 0.5, 9000, film=True)
    phone.shoot("zoomed-after-drag")
    # The bars of the day are below the numbers.
    for _ in range(4):
        bars = phone.find("^Your day", 3)
        if bars is not None and box(bars)[3] - box(bars)[1] > 120:
            break
        shell("input swipe 540 2000 540 1700 400")
        time.sleep(1.5)
    bars = [n for n in phone.nodes() if re.match("Your day", n.get("content-desc") or "")]
    phone.shoot("bars")
    if not bars:
        phone.failed.append("no bars")
        return
    x1, y1, x2, y2 = box(max(bars, key=lambda n: box(n)[3] - box(n)[1]))
    run = max(info["long-a"]["runs"], key=lambda r: r[1] - r[0])
    shot = Film("run-open", 12)
    mark("open run")
    shell(f"input tap {round(x1 + (run[0] + run[1]) / 2 * (x2 - x1))} {(y1 + y2) // 2 + 10}")
    shot.end()
    phone.shoot("run")
    drags("run", films=True)
    phone.shoot("run-after-drags")
    phone.tap("Steepness")
    time.sleep(2)
    phone.shoot("run-steepness")
    phone.tap("Larger map")
    time.sleep(3)
    phone.shoot("run-full-screen")
    slide("run-full-slow", 0.02, 0.98, 6000)
    phone.back()
    phone.back()
    time.sleep(3)
    phone.shoot("back-to-the-day")
    slide("after-run-slow", 0.02, 0.98, 6000)


def tap_at(at):
    shell(f"input tap {(at[0] + at[2]) // 2} {(at[1] + at[3]) // 2}")


def replay(name, seconds, start=0.0):
    """Plays from [start] on film; with the page moving all the time nothing can be searched in it."""
    slide(f"{name}-to-start", 0.5, start, 600)
    play = box(phone.find("^Play$"))
    film = Film(name, seconds)
    mark(f"play {name}")
    tap_at(play)
    film.end()
    mark(f"pause {name}")
    tap_at(play)
    time.sleep(2.5)
    if phone.find("^Play$") is None:
        phone.failed.append(f"{name} does not pause")
    phone.shoot(f"{name}-paused")


def replay_part():
    open_day("long-a")
    weigh("before")
    replay("replay", 20)
    play = box(phone.find("^Play$"))
    large = box(phone.find("Larger map"))
    speed = [large[0], large[1] + 147, large[2], large[3] + 147]
    # Faster, looked at closely, and moved by a finger while it plays.
    for _ in range(2):
        shell("input tap 540 700 & input tap 540 700; wait")
        time.sleep(2)
    film = Film("replay-close", 24)
    mark("play close")
    tap_at(play)
    time.sleep(6)
    mark("speed 2")
    tap_at(speed)
    time.sleep(5)
    mark("speed 4")
    tap_at(speed)
    time.sleep(4)
    mark("by hand")
    shell("input swipe 540 700 800 560 800")
    film.end()
    tap_at(play)
    time.sleep(2)
    phone.shoot("replay-close-after")
    weigh("after two replays")
    phone.tap("Larger map")
    time.sleep(3)
    replay("replay-full", 12, 0.6)
    phone.back()
    # To the end by itself.
    slide("to-the-end", 0.5, 0.9, 600)
    phone.tap("^Play$")
    time.sleep(12)
    phone.shoot("replay-ended")
    if phone.find("^Play$") is None:
        phone.failed.append("the replay does not end")
    # Left while it plays: the page must go without a crash.
    tap_at(play)
    time.sleep(1)
    shell("input keyevent 4")
    time.sleep(3)
    weigh("closed")
    phone.shoot("closed")


def memory_part():
    open_day(SHORT)
    phone.back()
    weigh("after the short day")
    for turn in range(1, 7):
        for day in LONG:
            open_day(day)
            if turn in (1, 6):
                slide(f"{day}-{turn}", 0.1, 0.9, 2000)
                weigh(f"{turn} {day} open")
            phone.back()
        time.sleep(3)
        weigh(f"{turn} closed")
    open_day("long-a")
    phone.shoot("last-day")
    weigh("before the runs")


try:
    for _ in range(60):
        if "RUNNING_UNLOCKED" in shell("dumpsys user") and shell("ls -d /sdcard/Download").strip() == "/sdcard/Download":
            break
        time.sleep(2)
    time.sleep(15)
    adb("install", "-r", APK, check=True)
    shell("settings put system show_touches 1")
    adb("logcat", "-G", "64M")
    adb("logcat", "-c")
    shell(f"am start -W -n {APP}/.MainActivity")
    phone.find("^History", 60)
    time.sleep(40)
    phone.shoot("started")
    phone.tap("^History")
    for day in [SHORT] + LONG:
        bring(day)
        if phone.failed:
            raise RuntimeError(phone.failed)
    phone.shoot("history")
    {"drag": drag_part, "replay": replay_part, "memory": memory_part}[PART]()
    if f"Process: {APP}" in adb("logcat", "-d", "-b", "crash"):
        phone.failed.append("the app crashed")
    if f"ANR in {APP}" in adb("logcat", "-d"):
        phone.failed.append("the app did not answer")
finally:
    phone.shoot("end")
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d", "-v", "epoch"))
    json.dump(memory, open(f"{OUT}/memory.json", "w"), indent=1)
print("FAILED: " + "; ".join(phone.failed) if phone.failed else "All steps worked")
sys.exit(bool(phone.failed))
