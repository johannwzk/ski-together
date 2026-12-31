#!/usr/bin/env python3
"""Checks on an emulator that messages and calls for help from the group reach a
phone with a dark screen and one in use: how soon, how often, and what tapping them shows.

Usage: messages.py <apk> <server binary> <folder for pictures>
"""
import sys, time

from emulator import *

MESSAGE, HELP = 7357, 7358
AT = {"lat": 47.0735, "lon": 10.4766, "ele": 1790}


def say(kind, token, **place):
    api("PUT", "/api/me/message", {"kind": kind, **place}, token=token)
    return time.time()


def call_for_help(id, token):
    api("PUT", f"/api/me/help/{id}", {"at": int(time.time() * 1000), "accuracy": 8, **AT}, token=token)
    return time.time()


def points():
    return stored("SELECT count(*) FROM points") or 0


network = Network()
network.start()
server, jonas, code, lena = open_group(PROXY)
ids = {m["name"]: m["id"] for m in api("GET", "/api/group", token=lena)["members"]}
hers, his = ids["Lena"], ids["Jonas"]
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
    begin, recorded = time.time(), points()

    print("\n== messages", flush=True)
    told(MESSAGE, "tells that Lena is waiting", say("waiting", lena), "^Lena is waiting for you$", 50, hers)
    told(MESSAGE, "tells that Jonas has a break", say("onBreak", jonas), "^Jonas is having a break$", 50, his)
    told(MESSAGE, "tells where Lena wants us", say("comeToMe", lena, **AT), "^Lena: come to me$", 50, hers)
    print("text:", (notice(MESSAGE, hers) or "??")[1])
    now = notice(MESSAGE, his)
    check("each person has one notice", bool(now), now)
    times = shown(MESSAGE, hers), shown(MESSAGE, his)
    check("tells each once", times == (2, 1), times)
    tap_notice("Lena: come to me", "message")
    check("tapping it shows Lena", bool(find("Come to me", 10)))

    print("\n== help", flush=True)
    screen_off()
    told(MESSAGE, "tells that Jonas is waiting", say("waiting", jonas), "^Jonas is waiting for you$", 50, his)
    told(HELP, "tells that Lena needs help", call_for_help("a1", lena), "^Lena needs help$", 50, hers)
    now = notice(HELP, hers)
    check("on the channel for help", bool(now) and now[2] == "help", now)
    dump = adb("shell", "dumpsys", "notification", "--noredact")
    whole = re.search(r"android\.bigText=\S+ \((.*?)\)\n", dump)
    check("pulled down it shows the whole text", bool(now and whole) and whole[1] == now[1], whole and whole[1])
    print("\n".join(sorted({c for c in re.findall(r"NotificationChannel\{[^\n]*", dump) if "mId='help'" in c})))
    call_for_help("a1", lena)
    time.sleep(40)
    check("tells it once, also when the call is sent again", shown(HELP, hers) == 1, shown(HELP, hers))
    swipe_away()
    tap_notice("Lena needs help", "help")
    check("starting the app from it shows Lena", bool(find("Needs help", 20)))
    tap("^On my way$")
    time.sleep(3)
    me = next(m for m in api("GET", "/api/group", token=lena)["members"] if m["name"] == "Alex")
    check("one tap tells that I am coming", (me.get("message") or {}).get("kind") == "onMyWay", me.get("message"))
    shoot("32-on-my-way")
    screen_off()
    api("DELETE", "/api/me/help/a1", token=lena)
    told(HELP, "tells quietly that it is over", time.time(), "^The call for help from Lena is over$", 60, hers)
    now = notice(HELP, hers)
    check("on the quiet channel", bool(now) and now[2] == "helpOver", now)
    check("and nothing is left of the call", not notice(HELP, "bundle"))

    print("\n== no reception for a minute", flush=True)
    flight_mode(True)
    call_for_help("b1", jonas)
    time.sleep(60)
    flight_mode(False)
    told(HELP, "tells of the call once there is reception again", wait_for_network(), "^Jonas needs help$", 50, his)

    print("\n== with the app open", flush=True)
    api("DELETE", "/api/me/help/b1", token=jonas)
    wake_up()
    open_app()
    tap("My day")
    time.sleep(5)
    told(MESSAGE, "tells a message while another page is open", say("comeToMe", jonas, **AT), "^Jonas: come to me$", 10, his)
    told(HELP, "tells a call while another page is open", call_for_help("c1", lena), "^Lena needs help$", 10, hers)
    shoot("40-told-on-my-day")
    tap("^Together")
    time.sleep(3)
    before = shown(MESSAGE, hers)
    say("waiting", lena)
    check("the message is on the screen", bool(find("Waiting for you", 15)))
    time.sleep(5)
    check("and not told as well", shown(MESSAGE, hers) == before, shown(MESSAGE, hers) - before)
    told(HELP, "tells a call also there", call_for_help("c2", jonas), "^Jonas needs help$", 10, his)
    now = notice(HELP, his)
    check("on the channel for help", bool(now) and now[2] == "help", now)
    before = shown(HELP, his)
    screen_off()
    time.sleep(40)
    check("and not again once the app is closed", shown(HELP, his) == before, shown(HELP, his) - before)

    seconds = time.time() - begin
    check("recorded all the while", points() - recorded > seconds * 0.5, f"{points() - recorded} points in {seconds:.0f} s")
    check("no crash", f"Process: {APP}" not in adb("logcat", "-d", "-b", "crash"))
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    with open(f"{OUT}/notifications.txt", "w") as f:
        f.write(adb("shell", "dumpsys", "notification", "--noredact"))
    server.kill()
print("\nFAILED: " + "; ".join(failed) if failed else "\nAll steps worked")
sys.exit(bool(failed))
