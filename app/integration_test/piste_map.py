#!/usr/bin/env python3
"""Loads an invented piste map on an emulator the way a person does, and looks at it.

Usage: piste_map.py <apk built from piste_map_probe.dart> <folder for pictures>
"""
import re, sys, time

from phone import Phone, adb, shell

APK, OUT = sys.argv[1:3]
APP = "io.github.johannwzk.skitogether"
phone = Phone(OUT)


def said():
    return re.findall(r"PROBE (.*)", adb("logcat", "-d", "-s", "flutter"))


print(adb("install", "-r", "-g", APK, check=True))
adb("logcat", "-c")
shell(f"am start -W -n {APP}/.MainActivity")
phone.tap("^Together$", 60)
if phone.tap("^Piste map$"):
    phone.expect("from 127.0.0.1", "no word on where it comes from")
    phone.shoot("offer")
    phone.tap("^Download$")
    phone.shoot("loading")
    end = time.time() + 240
    while time.time() < end and not re.search("checked|failed", " ".join(said())):
        time.sleep(3)
    phone.expect("^Normal map$", "the piste map did not open")
    phone.shoot("piste-map")
    phone.tap("^Show everybody$")
    phone.shoot("all")
    width, height = map(int, re.findall(r"\d+", shell("wm size"))[:2])
    for _ in range(2):
        x, y = width // 2, height // 3
        shell(f"input tap {x} {y} & sleep 0.1; input tap {x} {y}")
        time.sleep(1)
    phone.shoot("near")
    # Closed and opened again, without loading anything.
    shell(f"am force-stop {APP}")
    adb("logcat", "-c")
    shell(f"am start -W -n {APP}/.MainActivity")
    phone.tap("^Together$", 60)
    phone.tap("^Piste map$")
    phone.expect("^Normal map$", "the piste map was not kept")
    phone.shoot("again")
    time.sleep(5)

with open(f"{OUT}/log.txt", "w") as f:
    f.write(adb("logcat", "-d"))
print(*said(), sep="\n")
if not any("checked" in s for s in said()):
    phone.failed.append("not checked")
phone.failed += [s for s in said() if "failed" in s]
print("\n".join(phone.failed) or "ok")
sys.exit(bool(phone.failed))
