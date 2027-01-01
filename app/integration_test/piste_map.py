#!/usr/bin/env python3
"""Loads an invented piste map on an emulator the way a person does, and looks at it. Twice it
goes wrong before: the file is broken, then the process that reads it is killed, as Android does
when memory runs out.

Usage: piste_map.py <apk built from piste_map_probe.dart> <folder for pictures>
"""
import re, sys, time

from phone import Phone, adb, shell

APK, OUT = sys.argv[1:3]
APP = "io.github.johannwzk.skitogether"
phone = Phone(OUT)
log = []


def said():
    return re.findall(r"PROBE (.*)", adb("logcat", "-d", "-s", "flutter"))


def pid(name):
    return shell(f"pidof {name}").strip()


def goes_wrong(name):
    """What a person sees then: a plain word, and behind it the normal map."""
    phone.expect("could not open the file", f"{name}: not told", 60)
    phone.shoot(name)
    phone.expect_not("^Normal map$", f"{name}: the piste map opened")
    if pid(APP) != app:
        phone.failed.append(f"{name}: the app itself ended")


print(adb("install", "-r", "-g", APK, check=True))
adb("root")
time.sleep(3)
adb("wait-for-device")
adb("logcat", "-c")
shell(f"am start -W -n {APP}/.MainActivity")
phone.tap("(?m)^Together$", 60)
app = pid(APP)
if phone.tap("(?m)^Piste map$"):
    phone.expect("from 127.0.0.1", "no word on where it comes from")
    phone.shoot("offer")
    phone.tap("(?m)^Download$")
    goes_wrong("broken")

    phone.tap("(?m)^Try again$")
    killed = False
    end = time.time() + 60
    while not killed and time.time() < end:
        if pid(f"{APP}:pdf"):
            # Killed while it still starts, Android starts it again and the map opens after all.
            time.sleep(3)
            if reader := pid(f"{APP}:pdf"):
                shell(f"kill -9 {reader}")
                killed = True
    if not killed:
        phone.failed.append("no process for the PDF")
    goes_wrong("killed")

    phone.tap("(?m)^Try again$")
    phone.shoot("loading")
    most = 0
    end = time.time() + 240
    while time.time() < end and not re.search("checked|failed: (?!unreadable)", " ".join(said())):
        if reader := pid(f"{APP}:pdf"):
            seen = re.search(r"VmHWM:\s*(\d+)", shell(f"cat /proc/{reader}/status"))
            most = max(most, int(seen[1]) if seen else 0)
        time.sleep(0.3)
    log.append(f"reading the PDF took at most {most * 1024 // 1000000} MB in its own process")
    phone.expect("(?m)^Normal map$", "the piste map did not open")
    phone.shoot("piste-map")
    phone.tap("(?m)^Show everybody$")
    phone.shoot("all")
    width, height = map(int, re.findall(r"\d+", shell("wm size"))[:2])
    for _ in range(2):
        x, y = width // 2, height // 3
        shell(f"input tap {x} {y} & sleep 0.1; input tap {x} {y}")
        time.sleep(1)
    phone.shoot("near")
    if pid(f"{APP}:pdf"):
        phone.failed.append("the process for the PDF stays")

log += said()
with open(f"{OUT}/log.txt", "w") as f:
    f.write(adb("logcat", "-d"))
if phone.failed:
    print("Nothing is tried after a failure.")
else:
    # Closed and opened again, without loading anything.
    shell(f"am force-stop {APP}")
    shell(f"am start -W -n {APP}/.MainActivity")
    phone.tap("(?m)^Together$", 60)
    phone.tap("(?m)^Piste map$")
    phone.expect("(?m)^Normal map$", "the piste map was not kept")
    phone.shoot("again")

print(*log, sep="\n")
if not any("checked" in s for s in log):
    phone.failed.append("not checked")
phone.failed += [s for s in log if "failed" in s and s != "failed: unreadable"]
print("\n".join(phone.failed) or "ok")
sys.exit(bool(phone.failed))
