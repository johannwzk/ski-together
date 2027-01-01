"""Throwaway: what a map with two riding friends costs, with the app before and after.

measure.py <folder with before.apk and after.apk> <server> <out>
"""
import re, subprocess, sys, threading, time
import emulator
from emulator import BOTTOM, TOP, APP, adb, api, between, find, shoot, tap, become_root, open_link, start_server, PHONE
import tempfile

APKS = sys.argv[1]
MID = between(BOTTOM, TOP, 0.45)
SECONDS = 60
riding = True


class Rider(threading.Thread):
    daemon = True

    def __init__(self, token, part):
        super().__init__()
        self.token, self.part = token, part

    def run(self):
        while True:
            if riding:
                self.part = (self.part + 10 / 300) % 1
            lat, lon, ele = between(BOTTOM, TOP, self.part)
            now = int(time.time() * 1000)
            lift = {"kind": "lift", "featureId": "w51842448", "featureName": "Medrigjochbahn", "since": now - int(self.part * 300000)}
            try:
                api("POST", "/api/position", {"lat": lat, "lon": lon, "ele": ele, "time": now, "speed": 4.5 if riding else 0,
                    "accuracy": 5, "battery": 60, "activity": lift if riding else {"kind": "rest", "since": now}}, self.token)
            except OSError as e:
                print("rider:", e)
            time.sleep(10)


def here():
    while True:
        subprocess.run(["adb", "emu", "geo", "fix", f"{MID[1]:.6f}", f"{MID[0]:.6f}", "1400", "10", "0"], capture_output=True)
        time.sleep(1)


def cpu(pid):
    """Seconds of each thread so far."""
    out = {}
    for line in adb("shell", f"cat /proc/{pid}/task/*/stat 2>/dev/null").splitlines():
        m = re.match(r"(\d+) \((.*)\) \S (.*)", line)
        if m:
            rest = m[3].split()
            out[(m[1], m[2])] = (int(rest[10]) + int(rest[11])) / 100
    return out


def measure(what):
    pid = adb("shell", "pidof", APP).split()[0]
    adb("shell", "dumpsys", "gfxinfo", APP, "reset")
    adb("shell", "dumpsys", "SurfaceFlinger", "--timestats", "-clear", "-enable")
    a, begin = cpu(pid), time.time()
    time.sleep(SECONDS)
    b, took = cpu(pid), time.time() - begin
    used = sorted(((b[k] - a.get(k, 0), k[1]) for k in b), reverse=True)
    stats = adb("shell", "dumpsys", "SurfaceFlinger", "--timestats", "-dump", "-disable")
    gfx = adb("shell", "dumpsys", "gfxinfo", APP)
    with open(f"{emulator.OUT}/{what}.txt", "w") as f:
        f.write(stats + "\n\n" + gfx)
    layers = [(int(m[2]), m[1]) for m in re.finditer(r"layerName = (.*?)\n.*?totalFrames = (\d+)", stats, re.S) if APP in m[1]]
    print(f"== {what}: CPU {100 * sum(u for u, _ in used) / took:.1f} % of a core,",
          ", ".join(f"{n} {100 * u / took:.1f}" for u, n in used[:7]), flush=True)
    print("   frames/s:", [f"{n / took:.1f} {l[-60:]}" for n, l in layers], flush=True)
    for line in gfx.splitlines():
        if re.search(r"Total frames|Janky frames:|(50|90|99)th percentile", line) and "gpu" not in line:
            print("  ", line.strip(), flush=True)


def prepare(apk, code):
    adb("uninstall", APP)
    adb("install", "-r", apk, check=True, timeout=180)
    for p in ("ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION", "POST_NOTIFICATIONS"):
        adb("shell", "pm", "grant", APP, f"android.permission.{p}")
    open_link(PHONE, code)
    find("Join .Ski day", 40)
    for _ in range(4):
        if not tap("Your name|[(]field[)]", 5, needed=False):
            break
        time.sleep(2)
        adb("shell", "input", "text", "Alex")
        if find("Alex", 5):
            adb("shell", "input", "keyevent", "KEYCODE_BACK")
            break
    tap("^Join$")
    tap("^Up to red$", 8, needed=False)
    find("Lena", 40)
    time.sleep(60)  # the map of the area
    for _ in range(3):  # what the app would like to have before the slopes
        if not tap("^Later$|^Not now$", 6, needed=False):
            break


become_root()
adb("shell", "cmd", "location", "set-location-enabled", "true")
threading.Thread(target=here, daemon=True).start()
server = start_server(PHONE, tempfile.mkdtemp())
group = api("POST", "/api/groups", {"groupName": "Ski day in See", "memberName": "Jonas", "color": 0xF57C00,
                                    "expiresAt": int(time.time() + 86400) * 1000})
code = group["group"]["inviteCode"]
lena = api("POST", "/api/join", {"code": code, "memberName": "Lena", "color": 0xD81B9A})
Rider(group["token"], 0.2).start()
Rider(lena["token"], 0.5).start()
try:
    for round in (1, 2):
        for name in ("before", "after"):
            riding = True
            prepare(f"{APKS}/{name}.apk", code)
            shoot(f"{name}-{round}-riding")
            measure(f"{name}-{round}-riding")
            tap("Lena")  # the map follows her
            time.sleep(6)
            shoot(f"{name}-{round}-following")
            measure(f"{name}-{round}-following")
            if round == 1:
                subprocess.run(["adb", "shell", "screenrecord", "--time-limit", "25", "/sdcard/v.mp4"])
                adb("pull", "/sdcard/v.mp4", f"{emulator.OUT}/{name}.mp4")
            adb("shell", "input", "keyevent", "KEYCODE_BACK")
            time.sleep(2)
            if find("Together", 5):
                tap("History")
            time.sleep(5)
            shoot(f"{name}-{round}-other-tab")
            measure(f"{name}-{round}-other-tab")
            tap("Together")
            riding = False
            time.sleep(45)
            shoot(f"{name}-{round}-standing")
            measure(f"{name}-{round}-standing")
finally:
    with open(f"{emulator.OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    server.kill()
