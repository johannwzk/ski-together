#!/usr/bin/env python3
"""Uses the finished app on an emulator like a person would, and takes pictures.

A friend's group already runs on a local server. The app is opened by the invite,
joins with one tap, records a ride up a lift and a run down, and shows everybody.

Usage: tour.py <apk> <server binary> <folder for pictures>
"""
import json, os, re, subprocess, sys, tempfile, threading, time, urllib.request
import xml.etree.ElementTree as ET

APK, SERVER, OUT = sys.argv[1:4]
APP = "io.github.johannwzk.skitogether"
HERE = "http://127.0.0.1:8770"
PHONE = "http://10.0.2.2:8770"  # the same server, seen from the emulator
os.makedirs(OUT, exist_ok=True)

# A gondola and the piste below it in See, Austria. © OpenStreetMap contributors (ODbL)
BOTTOM, TOP = (47.0824, 10.46383, 1037), (47.07336, 10.47671, 1795)
failed = []


def adb(*args, check=False):
    done = subprocess.run(["adb", *args], capture_output=True, timeout=90)
    if check and done.returncode:
        raise RuntimeError(done.stderr.decode())
    return done.stdout.decode(errors="replace")


def api(method, path, body=None, token=None):
    request = urllib.request.Request(HERE + path, method=method)
    request.add_header("Content-Type", "application/json")
    if token:
        request.add_header("Authorization", "Bearer " + token)
    data = None if body is None else json.dumps(body).encode()
    with urllib.request.urlopen(request, data, timeout=10) as answer:
        return json.load(answer)


def shoot(name):
    time.sleep(1)
    with open(f"{OUT}/{name}.png", "wb") as f:
        f.write(subprocess.run(["adb", "exec-out", "screencap", "-p"], capture_output=True).stdout)
    print("picture", name, flush=True)


def nodes():
    adb("shell", "uiautomator", "dump", "/sdcard/ui.xml")
    try:
        seen = list(ET.fromstring(adb("exec-out", "cat", "/sdcard/ui.xml")).iter("node"))
    except ET.ParseError:
        return []
    # The emulator's own home screen sometimes hangs and its message covers the app.
    hung = [words(n) for n in seen if "isn't responding" in words(n)]
    if hung:
        print(hung, flush=True)
        if "Ski Together" in hung[0]:
            failed.append("the app hung")
        for n in seen:
            if words(n) == ("Wait" if "Ski Together" in hung[0] else "Close app"):
                x1, y1, x2, y2 = box(n)
                adb("shell", "input", "tap", str((x1 + x2) // 2), str((y1 + y2) // 2))
                time.sleep(2)
        return []
    return seen


def words(node):
    # Before Android 15 the label of an empty field is not listed.
    field = "(field)" if node.get("class") == "android.widget.EditText" else None
    return " ".join(filter(None, (node.get("text"), node.get("content-desc"), node.get("hint"), field)))


def find(pattern, seconds=25):
    end = time.time() + seconds
    while True:
        seen = nodes()
        hits = [n for n in seen if re.search(pattern, words(n))]
        if hits:
            # The innermost match: buttons lie inside panels that repeat their text.
            x1, y1, x2, y2 = min((box(n) for n in hits), key=lambda b: (b[2] - b[0]) * (b[3] - b[1]))
            return (x1 + x2) // 2, (y1 + y2) // 2
        if time.time() > end:
            print("on screen:", [words(n) for n in seen if words(n)], flush=True)
            return None


def box(node):
    return tuple(map(int, re.findall(r"\d+", node.get("bounds"))))


def tap(pattern, seconds=25, needed=True):
    at = find(pattern, seconds)
    if at:
        adb("shell", "input", "tap", str(at[0]), str(at[1]))
        time.sleep(1.5)
    elif needed:
        failed.append(f"nothing to tap: {pattern}")
        shoot(f"missing-{len(failed)}")
    return bool(at)


def between(a, b, part):
    return [x + (y - x) * part for x, y in zip(a, b)]


class Skier(threading.Thread):
    """Moves the emulator: up the gondola, a short wait, down again, and so on."""

    daemon = True

    def run(self):
        up, wait, down = 170, 15, 90
        for i in range(10**6):
            t = i % (up + wait + down)
            # The app trusts the speed the GPS reports, here in knots.
            if t < up:
                p, knots = between(BOTTOM, TOP, t / up), 16
            elif t < up + wait:
                p, knots = TOP, 0
            else:
                p, knots = between(TOP, BOTTOM, (t - up - wait) / down), 30
            subprocess.run(["adb", "emu", "geo", "fix", f"{p[1]:.6f}", f"{p[0]:.6f}", f"{p[2]:.0f}", "10", str(knots)],
                           capture_output=True)
            # Phones with a pressure sensor take height changes from it.
            pressure = 1013.25 * (1 - p[2] / 44330) ** 5.2559
            subprocess.run(["adb", "emu", "sensor", "set", "pressure", f"{pressure:.2f}"], capture_output=True)
            time.sleep(1)


class Friend(threading.Thread):
    daemon = True

    def __init__(self, token, activity, a, b, seconds):
        super().__init__()
        self.token, self.activity, self.a, self.b, self.seconds = token, activity, a, b, seconds

    def run(self):
        begin = time.time()
        while True:
            part = (time.time() - begin) % self.seconds / self.seconds
            lat, lon, ele = between(self.a, self.b, part)
            now = int(time.time() * 1000)
            try:
                api("POST", "/api/position", {
                    "lat": lat, "lon": lon, "ele": ele, "time": now, "speed": 5, "accuracy": 5,
                    "battery": 60, "activity": {**self.activity, "since": now - int(part * self.seconds * 1000)},
                }, self.token)
            except OSError as e:
                print("friend:", e)
            time.sleep(5)


server = subprocess.Popen([SERVER], env={
    **os.environ, "SKI_PUBLIC_URL": PHONE, "SKI_NAME": "Test", "SKI_BIND": "0.0.0.0",
    "SKI_PORT": "8770", "SKI_DATA_DIR": tempfile.mkdtemp(),
})
time.sleep(2)
try:
    group = api("POST", "/api/groups", {
        "groupName": "Ski day in See", "memberName": "Jonas", "color": 0xF57C00,
        "expiresAt": int(time.time() + 86400) * 1000})
    code = group["group"]["inviteCode"]
    lena = api("POST", "/api/join", {"code": code, "memberName": "Lena", "color": 0xD81B9A})
    Friend(group["token"], {"kind": "run", "featureName": "11"}, TOP, BOTTOM, 200).start()
    Friend(lena["token"], {"kind": "lift", "featureId": "w51842448", "featureName": "Medrigjochbahn"},
           BOTTOM, TOP, 300).start()

    adb("install", "-r", APK, check=True)
    adb("shell", "cmd", "location", "set-location-enabled", "true")
    adb("logcat", "-c")
    Skier().start()

    adb("shell", "am", "start", "-W", "-n", f"{APP}/.MainActivity")
    find("With friends", 60)
    shoot("01-first-open")
    adb("shell", f"am start -W -a android.intent.action.VIEW -d 'skitogether://join?server={PHONE}&code={code}' {APP}"
        .replace("&", "\\&"))
    find("Join .Ski day", 30)
    shoot("02-join")
    if tap("Your name|[(]field[)]"):
        adb("shell", "input", "text", "Alex")
        adb("shell", "input", "keyevent", "KEYCODE_BACK")
    tap("^Join$")
    tap("^Up to red$")
    find("Get ready")
    time.sleep(8)
    shoot("03-joined")
    # The app asks for everything on one page; Android's own pages follow and
    # differ between versions.
    for i in range(14):
        seen = " | ".join(words(n) for n in nodes())
        if re.search("Pause", seen):
            break
        if re.search("Location permission", seen):
            tap("(?i)allow all the time", 2, needed=False)
            adb("shell", "input", "keyevent", "KEYCODE_BACK")
        elif not (tap("(?i)^while using the app$", 0, needed=False) or tap("(?i)^allow$", 0, needed=False)
                  or tap("^Start$", 0, needed=False)):
            time.sleep(3)
        shoot(f"05-getting-ready-{i:02}")
    if not find("Pause", 20):
        failed.append("not recording")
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
    # The panel may rest lower than the button, and a slow emulator may lose a swipe.
    for swipes in range(1, 4):
        adb("shell", "input", "swipe", "540", "1700", "540", "500", "300")
        time.sleep(1)
        if find("Plan a route", 3):
            # More than one: the panel may have let go of the finger again.
            print(f"swipes until the panel was up: {swipes}", flush=True)
            break
    if tap("Plan a route"):
        time.sleep(10)
        shoot("13-plan-a-route")
        # The pistes have to be there; how long a slow emulator takes shows here.
        time.sleep(25)
        shoot("13-plan-a-route-later")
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

    state = api("GET", "/api/group", token=group["token"])["members"]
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
        f.write(log := adb("logcat", "-d"))
    # The emulator's GPS driver can block for good, with or without this app.
    if "WATCHDOG KILLING SYSTEM PROCESS" in log:
        failed.append("Android itself hung and restarted")
    if failed:
        # Tells what each thread waited for, also those of Android.
        adb("root")
        time.sleep(5)
        adb("pull", "/data/anr", f"{OUT}/anr")
    server.kill()
print("FAILED: " + "; ".join(failed) if failed else "All steps worked")
sys.exit(bool(failed))
