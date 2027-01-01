#!/usr/bin/env python3
"""Checks on an emulator with a dark screen that the group hears of a possible accident
only after a hard knock and a while without moving, and that it is over once they ride on.

Usage: possible_accident.py <apk> <server binary> <folder for pictures>
"""
import sys, time

from emulator import *


def position():
    """What the group knows of the phone."""
    member = next(m for m in api("GET", "/api/group", token=jonas)["members"] if m["name"] == "Alex")
    return member.get("position") or {}


def activity():
    return (position().get("activity") or {}).get("kind")


def wait(what, condition, seconds):
    begin = time.time()
    while not condition() and time.time() < begin + seconds:
        time.sleep(1)
    seconds = time.time() - begin
    check(what, condition(), f"after {seconds:.0f} s, {activity()}")


def feels_knocks():
    """Whether the app listens to the sensor. Its names are lost in a release, its number is not."""
    uid = re.search(r"userId=(\d+)", adb("shell", "dumpsys", "package", APP))[1]
    listening = re.split(r"Connection Number", adb("shell", "dumpsys", "sensorservice").split("Previous Registrations")[0])
    return any(f"uid {uid}" in c and "ccelerometer" in c for c in listening[1:])


def flag():
    return bool(position().get("possibleAccident"))


def stop(knock):
    skier.moving = False
    if knock:
        adb("emu", "sensor", "set", "acceleration", "20:70:10")
        time.sleep(1)
        adb("emu", "sensor", "set", "acceleration", "0:9.8:0")


network = Network()
network.start()
server, jonas, code, lena = open_group(PROXY)
try:
    become_root()
    install()
    skier = Skier()
    skier.start()
    open_app()
    find("With friends", 60)
    join(PROXY, code)
    start_recording()
    screen_off()

    print("\n== on a lift a knock means nothing", flush=True)
    wait("on a lift", lambda: activity() == "lift", 400)
    time.sleep(10)
    check("the sensor is off", not feels_knocks())

    print("\n== stopping without a knock", flush=True)
    wait("on a run", lambda: activity() == "run", 300)
    wait("the sensor is on", feels_knocks, 10)
    stop(knock=False)
    time.sleep(150)
    check("is a break", not flag(), activity())

    print("\n== stopping with one", flush=True)
    skier.moving = True
    wait("on a run again", lambda: activity() == "run", 60)
    time.sleep(12)
    stop(knock=True)
    time.sleep(90)
    check("nothing is said too early", not flag())
    wait("then the group knows", flag, 70)
    skier.moving = True
    wait("and it is over once they ride on", lambda: not flag(), 40)
    check("no crash", f"Process: {APP}" not in adb("logcat", "-d", "-b", "crash"))
finally:
    with open(f"{OUT}/sensors.txt", "w") as f:
        f.write(adb("shell", "dumpsys", "sensorservice"))
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    server.kill()
print("\nFAILED: " + "; ".join(failed) if failed else "\nAll steps worked")
sys.exit(bool(failed))
