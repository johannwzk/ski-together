#!/usr/bin/env python3
"""The piste map of Ischgl – Samnaun on an emulator as a person uses it, with the resort's own
file, loaded once from the resort. The picture is not ours to pass on: nothing of it leaves the
computer this runs on, it is only compared there with the same page drawn by another program,
and the results are words and numbers.

Usage: piste_map_real.py <apk built from piste_map_real.dart> <server binary> <folder for the log>
"""
import hashlib, http.server, io, json, math, os, re, shutil, struct, subprocess, sys, tarfile, tempfile, threading, time
import urllib.error, urllib.request

import numpy as np
from PIL import Image

import emulator
from emulator import *

emulator.shoot = lambda name: None  # no pictures
Image.MAX_IMAGE_PIXELS = None
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MAPS = f"{ROOT}/tool/piste_maps/maps"
FILES = f"/data/data/{APP}/files/piste_maps/ischgl"
RECIPE = json.load(open(f"{ROOT}/tool/piste_maps/recipes/ischgl.json"))
SHA = json.load(open(f"{MAPS}/ischgl.json"))["source"]["sha256"]
PRIVATE = tempfile.mkdtemp()  # what belongs to the resort

RED, BLUE, BLACK = (0xED, 0x1C, 0x24), (0x0E, 0x88, 0xD3), (0x23, 0x1F, 0x20)
# Halfway down four pistes, far from others, and where the resort printed their numbers.
# © OpenStreetMap contributors (ODbL)
PLACES = [
    ("37", "w51034222", (46.977983, 10.288066, 2200), (0.6921, 0.4059), RED),
    ("15", "w268024822", (46.959498, 10.325834, 2500), (0.5357, 0.2572), BLACK),
    ("60", "w681240971", (46.971878, 10.393416, 2100), (0.1992, 0.3756), BLUE),
    ("80c", "w32347121", (46.947085, 10.309348, 2500), (0.6126, 0.1818), RED),
]
LIFT = ("E4", "Gampenbahn", (0.6659, 0.2426))
FRIENDS = {"Jonas": ("72", "w32345210", (46.972048, 10.336585, 2400), (0.4657, 0.3157)),
           "Lena": ("7", "w681572991", (46.997443, 10.329265, 1900), (0.4422, 0.5188))}


def note(what, value):
    print(f"value {what}: {value}", flush=True)


# ------------------------------------------------------------------ map data


class MapData(http.server.BaseHTTPRequestHandler):
    """The piste maps from this repository, everything else as published."""

    protocol_version = "HTTP/1.1"

    def do_GET(self):
        name = re.fullmatch(r"/ski-together/piste_maps/(\w+\.json)", self.path)
        try:
            if name:
                status, body = 200, open(f"{MAPS}/{name[1]}", "rb").read()
            else:
                with urllib.request.urlopen("https://johannwzk.github.io" + self.path, timeout=20) as answer:
                    status, body = answer.status, answer.read()
        except FileNotFoundError:
            status, body = 404, b""
        except urllib.error.HTTPError as e:
            status, body = e.code, b""
        except OSError:
            status, body = 503, b""
        self.send_response(status)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *_):
        pass


# ------------------------------------------------------------------ the phone


class Log(threading.Thread):
    """What the app tells, with the time it was told."""

    daemon = True

    def __init__(self):
        super().__init__()
        self.said, self.now = [], {}

    def run(self):
        while True:
            process = subprocess.Popen(["adb", "logcat", "-T", "1", "-s", "flutter"], stdout=subprocess.PIPE)
            for line in process.stdout:
                if m := re.search(r"PROBE (\w+) (.*)", line.decode(errors="replace")):
                    try:
                        value = json.loads(m[2])
                    except ValueError:
                        continue
                    self.said.append((time.time(), m[1], value))
                    self.now[m[1]] = value
                    if m[1] in ("state", "connects", "phone", "native", "real"):
                        print("app ", f"{time.time() - begin:.1f}", m[1], value, flush=True)
                elif b"flutter" in line and b"beginning" not in line:
                    print("log ", line.decode(errors="replace").strip()[:300], flush=True)
            time.sleep(1)

    def wait(self, what, fits, seconds):
        end = time.time() + seconds
        while time.time() < end:
            value = self.now.get(what)
            if value is not None and fits(value):
                return value
            time.sleep(0.1)
        return None


class Memory(threading.Thread):
    """What the app and its PDF process take, in MB, and what the phone has left."""

    daemon = True
    phase = "start"

    def __init__(self):
        super().__init__()
        self.most = {}

    def run(self):
        script = f"""while true; do for n in {APP} {APP}:pdf; do p=$(pidof $n); if [ -n "$p" ]; then
            echo "$n $(grep -E '^(Pss|SwapPss):' /proc/$p/smaps_rollup | tr -s ' \\n' ' ') $(grep -E '^(VmHWM|VmRSS|RssAnon):' /proc/$p/status | tr -s ' \\t\\n' ' ')"
            fi; done; grep MemAvailable /proc/meminfo; sleep 0.3; done"""
        while True:
            process = subprocess.Popen(["adb", "shell", script], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
            for line in process.stdout:
                line = line.decode(errors="replace")
                who = "pdf" if ":pdf" in line else "app" if APP in line else "phone"
                for key, kb in re.findall(r"(\w+):\s*(\d+)", line.replace(":pdf", "")):
                    now = self.most.setdefault(self.phase, {})
                    k, mb = f"{who} {key}", int(kb) * 1024 // 1000000
                    now[k] = min(now.get(k, mb), mb) if who == "phone" else max(now.get(k, 0), mb)
            time.sleep(1)


def sh(command, timeout=90):
    return adb("shell", command, timeout=timeout)


def pid():
    return sh(f"pidof {APP}").strip()


def network(on):
    flight_mode(not on)
    # Android 11 may keep the connection of the emulator.
    sh(f"svc wifi {'enable' if on else 'disable'}; svc data {'enable' if on else 'disable'}")


def online(seconds):
    end = time.time() + seconds
    while time.time() < end:
        if "1 received" in sh("ping -c1 -W1 10.0.2.2"):
            return True
        time.sleep(0.5)
    return False


def brake(on):
    """Good but not perfect reception, so that there is a middle of the download."""
    subprocess.run(["sudo", "nft", "delete", "table", "inet", "slow"], capture_output=True)
    if on:
        rules = """table inet slow {
            chain input {
                type filter hook input priority -300; policy accept;
                tcp sport 443 limit rate over 1250 kbytes/second burst 300 kbytes drop
            }
        }"""
        subprocess.run(["sudo", "nft", "-f", "-"], input=rules.encode(), check=True)


def still(seconds=15):
    """The view once nothing moves any more: where the picture's left upper corner is and how wide it is."""
    end = time.time() + seconds
    while time.time() < end:
        last = max((t for t, what, _ in log.said if what == "view"), default=0)
        if time.time() - last > 1.8 and log.now.get("view"):
            return log.now["view"]
        time.sleep(0.2)
    return log.now.get("view")


def screen():
    raw = subprocess.run(["adb", "exec-out", "screencap"], capture_output=True).stdout
    width, height = struct.unpack("<II", raw[:8])
    return np.frombuffer(raw[len(raw) - width * height * 4:], np.uint8).reshape(height, width, 4)[:, :, :3]


# ------------------------------------------------------------------ comparing


def grey(a):
    return np.asarray(a, np.float32) @ np.array([0.299, 0.587, 0.114], np.float32)


def alike(a, b, free=None):
    if free is not None:
        a, b = a[free], b[free]
    a, b = a - a.mean(), b - b.mean()
    return float((a * b).mean() / max(1e-6, a.std() * b.std()))


def coarse(a, by=4):
    h, w = a.shape[0] // by * by, a.shape[1] // by * by
    return a[:h, :w].reshape(h // by, by, w // by, by).mean(axis=(1, 3))


def painted_over(shape, x1, y1, left, top, width):
    """Where the app itself paints on the picture: dots, people, signs, names."""
    dp = int(re.findall(r"\d+", sh("wm density"))[-1]) / 160
    over = np.zeros(shape, bool)
    ys, xs = np.ogrid[:shape[0], :shape[1]]
    count = {}
    for i in range(12):
        for px, py, what in log.now.get(f"on{i}") or []:
            x, y = left + px * width - x1, top + py * width - y1
            if what == "dot" and width < 1300 * dp:
                continue
            count[what] = count.get(what, 0) + 1
            around = {"dot": 7.5, "me": 19, "person": 24, "ring": 30, "spot": 15}[what] * dp
            over |= (xs - x) ** 2 + (ys - y) ** 2 < around ** 2
            if what == "person":
                over |= (abs(xs - x) < 90 * dp) & (ys > y) & (ys < y + 50 * dp)
    return over, count


def edges(a):
    """How strong the finest differences are: what blurring takes away first."""
    return float(np.abs(np.diff(a, axis=0)).mean() + np.abs(np.diff(a, axis=1)).mean())


def compare_screen(what, reference, sharp=0.6):
    """The free part of the screen against the resort's page at the same place and size."""
    left, top, width = still()
    time.sleep(1.5)  # the tiles for it
    seen = screen()
    h, w = seen.shape[:2]
    x1, x2, y1, y2 = int(w * 0.04), int(w * 0.76), int(h * 0.2), int(h * 0.5)
    # Not beside the picture.
    x1, x2 = max(x1, math.ceil(left) + 4), min(x2, int(left + width) - 4)
    ratio = reference.height / reference.width
    y1, y2 = max(y1, math.ceil(top) + 4), min(y2, int(top + width * ratio) - 4)
    if x2 - x1 < 100 or y2 - y1 < 100:
        return check(f"{what}: enough of the picture to compare", False, (left, top, width))
    zoom = reference.width / width
    part = grey(seen[y1:y2, x1:x2])
    over, count = painted_over(part.shape, x1, y1, left, top, width)
    free = ~over

    def page(dx, dy):
        """The page as it would be on the screen, moved by so many of its pixels."""
        at = [(x1 + dx - left) * zoom, (y1 + dy - top) * zoom, (x2 + dx - left) * zoom, (y2 + dy - top) * zoom]
        if at[0] < 0 or at[1] < 0 or at[2] > reference.width or at[3] > reference.height:
            return None
        return grey(reference.resize((x2 - x1, y2 - y1), Image.Resampling.BILINEAR, box=at))

    tried = [(alike(part, p, free), dx, dy) for dx in (-4, -2, -1, -0.5, 0, 0.5, 1, 2, 4) for dy in (-4, -2, -1, -0.5, 0, 0.5, 1, 2, 4)
             if (p := page(dx, dy)) is not None]
    best = max(tried)
    there = page(best[1], best[2])
    small, small_there, small_free = coarse(part), coarse(there), coarse(over.astype(np.float32)) == 0
    parts = []
    for y in range(0, small.shape[0] - 23, 24):
        for x in range(0, small.shape[1] - 23, 24):
            box = np.s_[y:y + 24, x:x + 24]
            if small_free[box].mean() > 0.4 and small_there[box][small_free[box]].std() > 4:
                parts.append((alike(small[box], small_there[box], small_free[box]), x // 24, y // 24))
    parts.sort()
    rows = {(x, y): round(v * 100) for v, x, y in parts}
    print("parts, % alike:", *[" ".join(f"{rows.get((x, y), '-'):>3}" for x in range(small.shape[1] // 24)) for y in range(small.shape[0] // 24)], sep="\n  ", flush=True)
    middle = float(np.median([v for v, _, _ in parts])) if parts else 0
    whole = alike(small, small_there, small_free)
    check(f"{what}: it is the resort's picture, at the right place",
          middle > 0.9 and max(abs(best[1]), abs(best[2])) <= 2,
          f"alike {best[0]:.3f} to the pixel, without the finest things {whole:.3f}; "
          f"in {len(parts)} parts median {middle:.3f}, a tenth under {parts[len(parts) // 10][0] if parts else 0:.3f}, least {parts[0][0] if parts else 0:.3f}; "
          f"off by {best[1:]} px, picture {width:.0f} px wide on a screen of {w}, brightness off by {(part - there)[free].mean():.1f}; "
          f"the app paints on {over.mean() * 100:.0f} % of it: {count}, {log.now.get('lines')} lines")
    ratio = edges(part) / max(1e-6, edges(there))
    check(f"{what}: sharp", ratio > sharp, f"edges {ratio:.2f} of the page's")


def compare_tiles(reference):
    raw = subprocess.run(["adb", "exec-out", f"cd {FILES} && tar c . 2>/dev/null"], capture_output=True).stdout
    tar = tarfile.open(fileobj=io.BytesIO(raw))
    kept = json.load(tar.extractfile("./picture.json"))
    check("the tiles are of the resort's file", kept["sha256"] == SHA)
    note("size of the picture", (kept["width"], kept["height"], kept["levels"]))
    for level in range(kept["levels"]):
        width, height = kept["width"] >> level, math.ceil(kept["height"] / (1 << level))
        page = np.asarray(reference if level == 0 else reference.resize((width, height), Image.Resampling.BOX))
        worst, all_alike, off, sharp, blank, count, missing = 1, [], [], [], 0, 0, 0
        for y in range(math.ceil(height / 512)):
            for x in range(math.ceil(width / 512)):
                try:
                    tile = np.asarray(Image.open(io.BytesIO(tar.extractfile(f"./{kept['folder']}/{level}/{x}_{y}.jpg").read())).convert("RGB"))
                except KeyError:
                    missing += 1
                    continue
                count += 1
                there = page[y * 512:(y + 1) * 512, x * 512:(x + 1) * 512]
                h, w = min(tile.shape[0], there.shape[0]), min(tile.shape[1], there.shape[1])
                if h < 40 or w < 40:
                    continue
                a, b = grey(tile[:h, :w]), grey(there[:h, :w])
                off.append(float(np.abs(a - b).mean()))
                if b.std() < 6:
                    continue
                blank += a.std() < 1
                all_alike.append(alike(a, b))
                sharp.append(edges(a) / max(1e-6, edges(b)))
        check(f"level {level}: every tile is there and shows its part of the page",
              not missing and not blank and np.median(all_alike) > 0.9 and min(all_alike) > 0.6,
              f"{count} tiles, {missing} missing, {blank} blank, alike: median {np.median(all_alike):.3f}, least {min(all_alike):.3f}; "
              f"brightness off by {np.mean(off):.1f} of 255; edges {np.median(sharp):.2f} of the page's")


def painted_near(reference, at, color, reach):
    """How far, in widths of the picture, the nearest spot of this colour is on the page."""
    x, y, r = at[0] * reference.width, at[1] * reference.width, int(reach * reference.width)
    x1, y1 = max(0, int(x) - r), max(0, int(y) - r)
    part = np.asarray(reference.crop((x1, y1, int(x) + r, int(y) + r)), np.int32)
    ys, xs = np.nonzero(np.abs(part - np.array(color)).max(axis=2) < 26)
    if not len(xs):
        return None
    return float(np.hypot(xs + x1 - x, ys + y1 - y).min() / reference.width)


def off_by(a, b):
    return math.hypot(a[0] - b[0], a[1] - b[1])


# ------------------------------------------------------------------ the steps


def open_piste_map(name, seconds):
    asked = time.time()
    tap("(?m)^Piste map$")
    shown = log.wait("view", bool, seconds)
    check(f"{name}: the piste map opens", bool(shown), f"{time.time() - asked:.1f} s after the tap was begun")
    return bool(shown)


def me_at(place, first=False):
    ref, way, there, number, color = place
    skier.bottom = there
    if not first:
        time.sleep(7)
        tap("Go to my position")
    me = log.wait("me", lambda m: off_by(m, number) < 0.015, 30) or log.now.get("me")
    if not me:
        print("phone:", log.now.get("phone"), "native:", log.now.get("native"), "asked for:", there[:2], "real:", log.now.get("real"),
              "on screen:", [words(n) for n in nodes() if words(n)], flush=True)
        return check(f"me on {ref}", False, "not on the map")
    check(f"me on {ref}: beside its printed number", off_by(me, number) < 0.012 and me[2] == way,
          f"{off_by(me, number):.4f} widths from the number, along {me[2]}, may be off by {me[3]}")
    gap = painted_near(reference, me, color, 0.02)
    check(f"me on {ref}: on the painted line", gap is not None and gap < 0.003,
          f"{'none' if gap is None else round(gap * 8192)} px of 8192 from its colour")
    left, top, width = still()
    x, y = left + me[0] * width, top + me[1] * width
    seen = screen().astype(np.int32)
    part = seen[max(0, int(y) - 60):int(y) + 60, max(0, int(x) - 60):int(x) + 60]
    mine = log.now.get("color") or 0
    ys, xs = np.nonzero(np.abs(part - np.array([mine >> 16, mine >> 8 & 255, mine & 255])).max(axis=2) < 8)
    dot = (float(np.median(xs)) + max(0, int(x) - 60), float(np.median(ys)) + max(0, int(y) - 60)) if len(xs) > 40 else None
    check(f"me on {ref}: the dot is there on the screen", dot is not None and off_by(dot, (x, y)) < 12,
          f"{len(xs)} px of its colour {mine:06x}, there it is {seen[int(y), int(x)].tolist()}, {'' if dot is None else round(off_by(dot, (x, y)), 1)} px off")
    check(f"me on {ref}: not under the panel", 0.1 * seen.shape[0] < y < 0.66 * seen.shape[0], f"at {y / seen.shape[0]:.2f} of the height")


def touch(at):
    left, top, width = still()
    sh(f"input tap {round(left + at[0] * width)} {round(top + at[1] * width)}")
    time.sleep(2.5)


def two_taps(x, y):
    """Quickly after each other. The emulator may be too slow for it: then it was two single taps."""
    before = still()[2]
    for wait in (0.1, 0.05, 0.15, 0.1):
        sh(f"input tap {round(x)} {round(y)} & sleep {wait}; input tap {round(x)} {round(y)}")
        time.sleep(2)
        if still()[2] > before * 1.05:
            return True
        if any(words(n) == "Scrim" for n in nodes()):
            print("too slow for two taps, closed what one tap opened", flush=True)
            adb("shell", "input", "keyevent", "KEYCODE_BACK")
            time.sleep(1.5)
    return False


def closer(at):
    """As close as a person goes to tap one line among many."""
    for _ in range(4):
        left, top, width = still()
        x, y = left + at[0] * width, top + at[1] * width
        if width > 3000 or not (40 < x < 900 and 350 < y < 1500):
            break
        two_taps(x, y)


def tap_line(what, at, words_there):
    closer(at)
    touch(at)
    found = find(words_there, 12)
    check(f"a tap on the printed {what} finds it", bool(found))
    panel = find("^Route here$", 5)
    check(f"{what}: a route can be asked for", bool(panel))
    if panel:
        adb("shell", "input", "keyevent", "KEYCODE_BACK")
        gone("^Route here$")


def look_around(name):
    """Closer in two steps, and moved by a finger."""
    size = list(map(int, re.findall(r"\d+", sh("wm size"))[:2]))
    x, y = int(size[0] * 0.42), int(size[1] * 0.35)
    memory.phase = f"{name} zooming"
    for i in range(3):
        before = still()
        compare_screen(f"{name}, zoom {i}", reference, 0.45 if before[2] > 8192 else 0.6)
        if i < 2:
            two_taps(x, y)
            check(f"{name}: two taps bring it closer", still()[2] > before[2] * 1.05, f"{before[2]} to {still()[2]} px wide")
    memory.phase = f"{name} moving"
    before = still()
    sh(f"input swipe {int(size[0] * 0.7)} {y} {int(size[0] * 0.3)} {y - 200} 700")
    after = still()
    check(f"{name}: a finger moves it", before[0] - after[0] > size[0] * 0.25 and after[2] == before[2],
          f"by {after[0] - before[0]}, {after[1] - before[1]} px")
    compare_screen(f"{name}, moved", reference, 0.45)
    # Quickly to and fro, as with cold fingers in a hurry: many tiles at once.
    for _ in range(12):
        sh(f"input swipe {int(size[0] * 0.75)} {y} {int(size[0] * 0.15)} {y} 120; input swipe {int(size[0] * 0.2)} {y} {int(size[0] * 0.7)} {y + 300} 120")
    compare_screen(f"{name}, after moving quickly", reference, 0.45)
    check(f"{name}: the app still runs", pid() == app)


def asked_resort():
    return sum(what == "connects" and "samnaun" in value for _, what, value in log.said)


def where_is_the_phone(seconds):
    """The normal map without a recording."""
    begin = time.time()
    known = log.wait("phone", lambda p: p["at"], seconds)
    check("the normal map knows where I am", bool(known), f"after {time.time() - begin:.0f} s {known} native: {log.now.get('native')}")
    if not known:
        text = sh("dumpsys location")
        print(sh("settings get secure location_mode; cmd location is-location-enabled").split())
        print(*[line[:220] for line in text.splitlines() if re.search(r"provider|last|skitogether|fix", line, re.I)][:80], sep="\n", flush=True)


def recording():
    """The usual case: the ski day is being recorded."""
    print("\n== with a recording", flush=True)
    memory.phase = "with a recording"
    tap("(?m)^Normal map$")
    skier.bottom = PLACES[2][2]
    time.sleep(5)
    start_recording()
    tap("^Together")
    time.sleep(10)
    if open_piste_map("recording", 15):
        me_at(PLACES[2])
        me_at(PLACES[0])


def meet_friends():
    people = log.now.get("people") or {}
    for name, (ref, way, _, number) in FRIENDS.items():
        there = people.get(name)
        check(f"{name} stands on {ref}", bool(there) and off_by(there, number) < 0.012 and there[2] == way,
              there and f"{off_by(there, number):.4f} widths from the number")


begin = time.time()
os.makedirs(OUT, exist_ok=True)
threading.Thread(target=http.server.ThreadingHTTPServer(("0.0.0.0", 8780), MapData).serve_forever, daemon=True).start()
server = start_server(PHONE, tempfile.mkdtemp())
try:
    group = api("POST", "/api/groups", {"groupName": "Ski day", "memberName": "Jonas", "color": 0xF57C00,
                                        "expiresAt": int(time.time() + 86400) * 1000})
    code = group["group"]["inviteCode"]
    lena = api("POST", "/api/join", {"code": code, "memberName": "Lena", "color": 0xD81B9A})
    for who, token in (("Jonas", group["token"]), ("Lena", lena["token"])):
        ref, way, at, _ = FRIENDS[who]
        Friend(token, {"kind": "skiing", "featureName": ref}, at, at, 200).start()
    become_root()
    brake(True)
    brake(False)
    # Hangs are read from Android's log below; the emulator's own programs must not cover the app.
    sh("settings put global hide_error_dialogs 1; settings put secure long_press_timeout 2000")
    time.sleep(30)  # it is still busy after booting
    note("Android", sh("getprop ro.build.version.release").strip())
    note("memory of the phone", sh("grep MemTotal /proc/meminfo").strip())
    sh("settings put system screen_off_timeout 1800000; svc power stayon true")
    install()
    for p in "ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION", "POST_NOTIFICATIONS":
        adb("shell", "pm", "grant", APP, f"android.permission.{p}")
    log, memory = Log(), Memory()
    log.start()
    skier = Skier()
    skier.moving, skier.bottom = False, PLACES[0][2]
    skier.start()
    open_app()
    find("With friends", 90)
    time.sleep(10)
    for _ in range(3):
        open_link(PHONE, code)
        if find("Join .Ski day", 30):
            break
        # A tap on the link again, as a person would.
        print(*[l[:260] for l in adb("logcat", "-d", "-s", "ActivityTaskManager", "ActivityManager").splitlines() if APP in l][-12:], sep="\n")
    join(PHONE, code)
    tap("^Up to red$", 10, needed=False)
    for _ in range(3):
        tap("^Later$|^Not now$", 4, needed=False)
    app = pid()
    memory.start()

    print("\n== loading, broken off in the middle", flush=True)
    tap("^Together")
    memory.phase = "normal map"
    check("the area has a piste map", bool(log.wait("state", lambda s: s["here"] == "ischgl", 60)))
    where_is_the_phone(60)
    tap("(?m)^Piste map$")
    check("it says whose map it is, from where and how large", bool(find(r"(?s)samnaun\.ch.*15\s*MB", 10)))
    brake(True)
    memory.phase = "loading"
    tap("(?m)^Download$")
    going = log.wait("state", lambda s: (s["progress"] or 0) >= 35 or s["preparing"] or s["problem"], 90)
    check("the resort gives the file out", bool(going) and not going["problem"], going)
    if going and going["problem"]:
        raise RuntimeError("Not asked again.")
    check("it could be broken off in the middle", not going["preparing"], going)
    network(False)
    cut = time.time()
    told_so = log.wait("state", lambda s: s["problem"], 120)
    check("it ends by itself without a network", bool(told_so) and told_so["problem"] == "offline", f"after {time.time() - cut:.0f} s: {told_so}")
    check("and says so in plain words", bool(find("Try again with a better connection", 10)))
    there = int(sh(f"stat -c %s {FILES}/map.pdf").strip() or 0)
    note("loaded until then", there)
    brake(False)
    network(True)
    note("the network is back", online(60))
    time.sleep(5)
    asked = time.time()
    count = len(log.said)
    tap("(?m)^Try again$")
    preparing = log.wait("state", lambda s: s["preparing"], 120)
    loaded = time.time()
    memory.phase = "preparing"
    file = subprocess.run(["adb", "exec-out", "cat", f"{FILES}/map.pdf"], capture_output=True).stdout
    check("a second tap goes on with it", bool(preparing), f"{loaded - asked:.1f} s for the rest")
    first = next((v["progress"] for _, what, v in log.said[count:] if what == "state" and v["progress"]), None)
    check("where it was broken off", first is not None and first >= 100 * there / 15192065 - 6, f"first told: {first} %")
    check("the file is complete", hashlib.sha256(file).hexdigest() == SHA, f"{len(file)} bytes")
    with open(f"{PRIVATE}/map.pdf", "wb") as f:
        f.write(file)
    done = log.wait("view", bool, 180)
    memory.phase = "piste map"
    check("the picture appears", bool(done), f"{time.time() - loaded:.1f} s after the last byte")
    if not done:
        print("on screen:", [words(n) for n in nodes() if words(n)])
        raise RuntimeError("Nothing to look at.")
    check("the app itself did not end", pid() == app)
    subprocess.run(["pdftoppm", "-f", "1", "-l", "1", "-scale-to-x", "8192", "-scale-to-y", "-1", "-singlefile", f"{PRIVATE}/map.pdf", f"{PRIVATE}/page"], check=True)
    reference = Image.open(f"{PRIVATE}/page.ppm").convert("RGB")
    note("the page drawn here", reference.size)

    print("\n== the picture", flush=True)
    note("storage in KB", sh(f"du -sk {FILES}").split()[0])
    note("files", sh(f"ls {FILES}").split())
    compare_tiles(reference)
    check("the process for the PDF has ended", not sh(f"pidof {APP}:pdf").strip())

    print("\n== where I am, and what is tapped", flush=True)
    memory.phase = "piste map"
    for i, place in enumerate(PLACES):
        me_at(place, first=i == 0)
        tap_line(place[0], place[3], rf"(?m)Piste {place[0]}\b")
    meet_friends()
    for _ in range(3):  # until the lift is on the screen
        left, top, width = still()
        if 60 < left + LIFT[2][0] * width < 900 and 400 < top + LIFT[2][1] * width < 1300:
            break
        sh("input swipe 400 800 700 1000 500" if top + LIFT[2][1] * width < 400 else "input swipe 500 1000 400 800 500")
    tap_line(LIFT[0], LIFT[2], LIFT[1])

    print("\n== closer and moved", flush=True)
    look_around("new")
    tap("Show everybody")
    compare_screen("everybody", reference)

    print("\n== closed and opened again", flush=True)
    memory.phase = "reopened"
    tap("(?m)^Normal map$")
    check("back to the normal map", bool(find("(?m)^Piste map$", 15)) and log.now.get("view") is None)
    open_piste_map("again", 15)
    compare_screen("again", reference)

    for name, on in (("after a restart", True), ("after a restart without a network", False)):
        print(f"\n== {name}", flush=True)
        memory.phase = name
        network(on)
        sh(f"am force-stop {APP}")
        time.sleep(2)
        log.now.clear()
        before = asked_resort()
        open_app()
        tap("^Together", 60)
        app = pid()
        note("network", online(20 if on else 3))
        if open_piste_map(name, 30):
            compare_screen(name, reference)
            me_at(PLACES[3 if on else 1])
            tap_line(PLACES[3 if on else 1][0], PLACES[3 if on else 1][3], rf"(?m)Piste {PLACES[3 if on else 1][0]}\b")
            if not on:
                look_around("offline")
        check(f"{name}: nothing is loaded from the resort again", asked_resort() == before)
    network(True)
    recording()
except Exception as e:
    import traceback
    traceback.print_exc()
    failed.append(f"ended early: {e}")
finally:
    server.kill()
    brake(False)
    shutil.rmtree(PRIVATE, ignore_errors=True)

print("\n== numbers", flush=True)
for phase, most in memory.most.items():
    note(f"memory in MB, {phase}", most)
note("connections to the resort, also those tried without a network", asked_resort())
events = adb("logcat", "-d", "-b", "events")
crash = adb("logcat", "-d", "-b", "crash")
ended = [line.strip()[:200] for line in events.splitlines() if APP in line and re.search("am_kill|am_crash|am_anr|am_low_memory|killinfo", line)]
note("ends of the app told by Android", ended)
note("crashes", [line.strip()[:200] for line in crash.splitlines()][:30])
print("\n".join(failed) or "ok")
sys.exit(bool(failed))
