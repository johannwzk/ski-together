#!/usr/bin/env python3
"""Updates older releases that are in a group: Alex stays in it, and their friend sees where they
are. The key to the group has moved out of the file that Android's backup takes along.

Usage: update_private.py <server binary> <folder for pictures> <apk> <apk of an older release>...
"""
import os, sys, threading, time

from days import *

SERVER, OUT, APK, *OLDER = sys.argv[1:]
phone = SkiPhone(OUT)


def stand_still():
    while True:
        adb("emu", "geo", "fix", str(BOTTOM[1]), str(BOTTOM[0]), str(BOTTOM[2]))
        time.sleep(1)


def update(old):
    adb("uninstall", APP)
    adb("install", old, check=True)
    release = os.path.basename(old).removesuffix(".apk")
    print(f"--- {release}", flush=True)
    friend, code = new_group()
    phone.open_app()
    phone.join_group(code, first=False)
    phone.expect("Jonas", f"{release}: the friend is not shown")
    before = phone.import_days()
    was = membership(on_phone()[1])
    phone.shoot(f"{release}-before")

    # As the phone does it: whatever the app was at is over.
    adb("install", "-r", APK, check=True)
    phone.open_app()
    phone.tap("^Together")
    phone.expect("Jonas", f"{release}: the friend is gone after the update", 40)
    phone.shoot(f"{release}-after")
    now = membership(private_values())
    phone.check(f"{release}: the same place in the group",
                bool(now) and (now["token"], now["memberId"]) == (was["token"], was["memberId"]))
    phone.same(f"{release}: after the update", before, on_phone()[0])

    phone.tap("^My day")
    phone.get_ready()
    for _ in range(30):
        alex = next(m for m in api("/api/group", token=friend)["members"] if m["name"] == "Alex")
        if alex.get("position"):
            break
        time.sleep(2)
    phone.check(f"{release}: Jonas sees where Alex is", bool(alex.get("position")))
    phone.shoot(f"{release}-recording")
    phone.tap("^Stop$")
    phone.tap("End and save", 8, needed=False)
    time.sleep(3)
    phone.home()
    time.sleep(10)

    # Not even where the database has thrown something away.
    for file in ("ski.db", "ski.db-wal"):
        adb("pull", f"{FILES}/{file}", f"{OUT}/last")
        with open(f"{OUT}/last", "rb") as f:
            content = f.read()
        os.remove(f"{OUT}/last")
        for what, secret in {"key": was["token"], "invite": code, "own id": was["memberId"]}.items():
            phone.check(f"{release}: {file} does not hold the {what}", secret.encode() not in content)


server = start_server(SERVER)
phone.wait_until_ready()
try:
    shell("cmd location set-location-enabled true")
    threading.Thread(target=stand_still, daemon=True).start()
    for old in OLDER:
        update(old)
finally:
    failed = phone.finish(server)
sys.exit(failed)
