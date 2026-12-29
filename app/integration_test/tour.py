#!/usr/bin/env python3
"""Uses the finished app on an emulator like a person would, and takes pictures.

A friend's group already runs on a local server. The app is opened by the invite,
joins with one tap, records a ride up a lift and a run down, and shows everybody.

Usage: tour.py <apk> <server binary> <folder for pictures>
"""
import json, sys, time

from phone import *

server, token, code, _ = open_group(PHONE)
try:
    install()
    Skier().start()

    open_app()
    find("With friends", 60)
    shoot("01-first-open")
    join(PHONE, code)
    time.sleep(8)
    shoot("03-joined")
    start_recording()
    time.sleep(45)
    shoot("10-riding-up")
    adb("shell", "input", "swipe", "540", "1700", "540", "500", "300")
    shoot("11-friends")
    tap("Lena")
    time.sleep(3)
    shoot("12-watching-lena")
    tap("My day")
    shoot("13-my-day")
    tap("Together")
    tap("^Back$", 8)
    # The panel may rest lower than the button.
    adb("shell", "input", "swipe", "540", "1700", "540", "500", "300")
    time.sleep(1)
    if tap("Plan a route"):
        time.sleep(3)
        shoot("13-plan-a-route")
        adb("shell", "input", "keyevent", "KEYCODE_BACK")
        time.sleep(2)
    tap("My day")
    time.sleep(150)
    shoot("14-my-day-later")
    tap("Together")
    time.sleep(4)
    shoot("15-together-later")
    adb("shell", "cmd", "uimode", "night", "yes")
    time.sleep(4)
    shoot("16-dark")
    time.sleep(20)
    shoot("16-dark-later")
    tap("My day")
    shoot("17-my-day-dark")
    adb("shell", "cmd", "uimode", "night", "no")
    time.sleep(2)
    tap("^Stop$")
    shoot("18-stop")
    tap("End and save", 8)
    tap("History")
    shoot("19-history")

    state = api("GET", "/api/group", token=token)["members"]
    me = [m for m in state if m["name"] == "Alex"]
    if not me:
        failed.append("the others do not see the new member")
    elif not me[0].get("position"):
        failed.append("the others do not see where the new member is")
    print(json.dumps(state, indent=1))
    if f"Process: {APP}" in adb("logcat", "-d", "-b", "crash"):
        failed.append("the app crashed")
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    server.kill()
print("FAILED: " + "; ".join(failed) if failed else "All steps worked")
sys.exit(bool(failed))
