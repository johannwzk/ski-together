#!/usr/bin/env python3
"""Uses the app in an iPhone simulator like a person would, and takes pictures.

Runs the server with two friends and moves the simulator up a gondola and down a
piste. Tour.swift does the tapping.

Usage: tour.py <Runner.app> <server binary> <folder for pictures>
"""
import json, os, subprocess, sys, tempfile, threading, time, urllib.request

APP, SERVER, OUT = map(os.path.abspath, sys.argv[1:4])
BUNDLE = "io.github.johannwzk.skitogether"
HERE = "http://127.0.0.1:8770"
FOLDER = os.path.dirname(os.path.abspath(__file__))
os.makedirs(OUT, exist_ok=True)

# A gondola and the piste below it in See, Austria. © OpenStreetMap contributors (ODbL)
BOTTOM, TOP = (47.0824, 10.46383, 1037), (47.07336, 10.47671, 1795)
UP, WAIT, DOWN = 170, 15, 90


def simctl(*args, check=True, **more):
    return subprocess.run(["xcrun", "simctl", *args], check=check, text=True, **more)


def api(method, path, body=None, token=None):
    request = urllib.request.Request(HERE + path, method=method)
    request.add_header("Content-Type", "application/json")
    if token:
        request.add_header("Authorization", "Bearer " + token)
    data = None if body is None else json.dumps(body).encode()
    with urllib.request.urlopen(request, data, timeout=10) as answer:
        return json.load(answer)


class Friend(threading.Thread):
    daemon = True

    def __init__(self, token, activity, a, b, seconds):
        super().__init__()
        self.token, self.activity, self.a, self.b, self.seconds = token, activity, a, b, seconds

    def run(self):
        begin = time.time()
        while True:
            part = (time.time() - begin) % self.seconds / self.seconds
            lat, lon, ele = [x + (y - x) * part for x, y in zip(self.a, self.b)]
            now = int(time.time() * 1000)
            try:
                api("POST", "/api/position", {
                    "lat": lat, "lon": lon, "ele": ele, "time": now, "speed": 5, "accuracy": 5,
                    "battery": 60, "activity": {**self.activity, "since": now - int(part * self.seconds * 1000)},
                }, self.token)
            except OSError as e:
                print("friend:", e)
            time.sleep(5)


class Skier(threading.Thread):
    """Moves the simulator. It knows no height and has no pressure sensor."""

    daemon = True

    def run(self):
        bottom, top = (f"{lat},{lon}" for lat, lon, _ in (BOTTOM, TOP))
        metres = 1400
        while True:
            for a, b, seconds in (bottom, top, UP), (top, bottom, DOWN):
                simctl("location", phone, "start", f"--speed={metres / seconds:.1f}", "--interval=1", a, b, check=False)
                time.sleep(seconds + WAIT)


listed = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))["devices"]
# The plain iPhone of the newest iOS.
runtime = max((k for k, v in listed.items() if "iOS" in k and any(d["name"].startswith("iPhone") for d in v)),
              key=lambda k: [int(n) for n in k.split("iOS-")[1].split("-")])
phones = [d for d in listed[runtime] if d["name"].startswith("iPhone")]
phone = min(phones, key=lambda d: (len(d["name"]), d["name"]))
print("on", phone["name"], runtime, "of", [d["name"] for d in phones], flush=True)
phone = phone["udid"]

server = subprocess.Popen([SERVER], env={
    **os.environ, "SKI_PUBLIC_URL": HERE, "SKI_NAME": "Test", "SKI_BIND": "127.0.0.1",
    "SKI_PORT": "8770", "SKI_DATA_DIR": tempfile.mkdtemp(),
})
log = None
try:
    simctl("bootstatus", phone, "-b", stdout=subprocess.DEVNULL)
    simctl("install", phone, APP)
    group = api("POST", "/api/groups", {
        "groupName": "Ski day in See", "memberName": "Jonas", "color": 0xF57C00,
        "expiresAt": int(time.time() + 86400) * 1000})
    code = group["group"]["inviteCode"]
    lena = api("POST", "/api/join", {"code": code, "memberName": "Lena", "color": 0xD81B9A})
    Friend(group["token"], {"kind": "skiing", "featureName": "11"}, TOP, BOTTOM, 200).start()
    Friend(lena["token"], {"kind": "lift", "featureId": "w51842448", "featureName": "Medrigjochbahn"},
           BOTTOM, TOP, 300).start()
    Skier().start()
    log = subprocess.Popen(
        ["xcrun", "simctl", "spawn", phone, "log", "stream", "--level", "info", "--predicate",
         'process == "Runner" AND (sender == "Runner" OR sender == "Flutter" OR sender == "Runner.debug.dylib")'],
        stdout=open(f"{OUT}/app.log", "w"), stderr=subprocess.STDOUT)

    project = os.path.join(tempfile.mkdtemp(), "Tour.xcodeproj")
    subprocess.run(["ruby", f"{FOLDER}/project.rb", FOLDER, project], check=True)
    done = subprocess.run(
        ["xcodebuild", "test", "-project", project, "-scheme", "Tour", "-destination", f"id={phone}",
         "-resultBundlePath", f"{tempfile.mkdtemp()}/tour.xcresult"],
        env={**os.environ, "TEST_RUNNER_PICTURES": OUT,
             "TEST_RUNNER_LINK": f"skitogether://join?server={HERE}&code={code}"},
        stdout=open(f"{OUT}/xcodebuild.log", "w"), stderr=subprocess.STDOUT, timeout=35 * 60)
    with open(f"{OUT}/xcodebuild.log") as f:
        for line in f:
            if "TOUR" in line or "error:" in line or "**" in line:
                print(line.rstrip())
    failed = done.returncode != 0

    members = api("GET", "/api/group", token=group["token"])["members"]
    print(json.dumps(members, indent=1))
    if not any(m["name"] == "Alex" and m.get("position") for m in members):
        print("FAILED: the others do not see where the new member is")
        failed = True
finally:
    server.kill()
    if log:
        log.kill()
sys.exit(failed)
