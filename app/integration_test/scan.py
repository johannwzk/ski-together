#!/usr/bin/env python3
"""Joins a group by scanning its QR code, with pictures of every step: first the camera is not
allowed, then it is allowed in the settings.

The camera of the emulator has to look at the code, see scan.yml. So the code is made first:

Usage: scan.py prepare <file for the code>
       scan.py <apk> <folder for pictures>
"""
import json, subprocess, sys, time, urllib.request

from phone import Phone, adb, shell

HERE, PHONE = "http://127.0.0.1:8770", "http://10.0.2.2:8770"
APP = "io.github.johannwzk.skitogether"


def api(method, path, body=None, token=None):
    request = urllib.request.Request(HERE + path, method=method)
    request.add_header("Content-Type", "application/json")
    if token:
        request.add_header("Authorization", "Bearer " + token)
    with urllib.request.urlopen(request, None if body is None else json.dumps(body).encode(), timeout=10) as answer:
        return json.load(answer)


if sys.argv[1] == "prepare":
    made = api("POST", "/api/groups", {"groupName": "Ski day", "memberName": "Jonas", "color": 0xF57C00,
                                       "expiresAt": int(time.time() + 86400) * 1000})
    subprocess.run(["qrencode", "-s", "7", "-o", "code.png", f"{PHONE}/j/{made['group']['inviteCode']}"], check=True)
    # The code on a table, a bit away and not quite straight. Held upright, the emulator sees only
    # a part of the picture, from 161 to 566 of its 1280 pixels.
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "lavfi", "-i", "color=0x706050:s=1280x720", "-i", "code.png",
                    "-filter_complex", "[1]format=rgba,rotate=0.15:c=none:ow=rotw(0.15):oh=roth(0.15)[c];"
                                       "[0][c]overlay=363-w/2:(H-h)/2", "-frames:v", "1", sys.argv[2]], check=True)
    with open("token.txt", "w") as f:
        f.write(made["token"])
    sys.exit()

APK, OUT = sys.argv[1:3]
phone = Phone(OUT)
with open("token.txt") as f:
    token = f.read()
try:
    adb("install", "-r", APK, check=True)
    adb("logcat", "-c")
    shell(f"am start -W -n {APP}/.MainActivity")
    phone.tap("With friends", 60)
    phone.tap_field("Your name")
    shell("input text Alex")
    time.sleep(1)
    phone.back()
    phone.tap("^Join group$")
    phone.tap("^Scan QR code$")
    phone.expect("(?i)take pictures", "Android does not ask for the camera")
    phone.shoot("question")
    if phone.find("(?i)record (video and )?audio", 0) is not None:
        phone.failed.append("asks for the microphone")
    phone.tap("(?i)^don.t allow$")
    phone.expect("The camera is not allowed", "nothing said when the camera is not allowed")
    phone.shoot("not-allowed")
    phone.home()
    shell(f"pm grant {APP} android.permission.CAMERA")
    # A slow emulator needs a while until the app is really away, as it is for anybody who went to
    # the settings. Back sooner than that, it was never gone.
    time.sleep(6)
    begin = time.time()
    shell(f"am start -n {APP}/.MainActivity")
    time.sleep(1)
    phone.shoot("camera")
    if phone.expect("Join .Ski day", "the code is not read", 40):
        print(f"read {time.time() - begin:.0f} s after coming back, starting and looking included", flush=True)
    phone.shoot("after-scan")
    phone.tap("^Join$")
    phone.expect("What do you like to ski", "not in after joining")
    phone.shoot("joined")
    if not any(m["name"] == "Alex" for m in api("GET", "/api/group", token=token)["members"]):
        phone.failed.append("not in the group")
    if APP in shell("dumpsys media.camera | grep 'Client Package Name'"):
        phone.failed.append("the camera stays on")
    if f"Process: {APP}" in adb("logcat", "-d", "-b", "crash"):
        phone.failed.append("the app crashed")
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
print("FAILED: " + "; ".join(phone.failed) if phone.failed else "All steps worked")
sys.exit(bool(phone.failed))
