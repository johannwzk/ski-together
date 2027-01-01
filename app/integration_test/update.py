#!/usr/bin/env python3
"""Checks on an emulator that an update of the app keeps what is on the phone:
saved days, settings, routes, the group and a running recording. Used with the server people
have, and with the new one, whose messages and calls for help the old app does not know.
It also tells how long the new version takes to compute a week of days again.

Usage: update.py <new apk> <server binary> <folder for pictures> <apk people have>
"""
import gzip, json, math, os, re, sys, time

from emulator import *

OLD = sys.argv[4]

# The days are only computed again when the new version detects runs differently.
DETECTION = int(re.search(r"detectionVersion = (\d+)", open(os.path.join(
    os.path.dirname(os.path.abspath(__file__)), "../lib/data/analysis.dart")).read())[1])


def installed():
    return re.search(r"versionName=(\S+)", adb("shell", "dumpsys", "package", APP))[1]


def me():
    return next((m for m in api("GET", "/api/group", token=token)["members"] if m["name"] == "Alex"), {})


def seen_since(moment, seconds=60):
    """Whether the others get positions measured after a moment."""
    end = time.time() + seconds
    while time.time() < end:
        if (me().get("position") or {}).get("time", 0) > moment * 1000:
            return True
        time.sleep(2)
    return False


def days():
    return rows("ski.db", "SELECT id, name, start, end FROM sessions WHERE state = 'finished' ORDER BY start")


def points():
    return stored("SELECT count(*) FROM points") or 0


def fill():
    """Gives the old version a week of seven hours a day, a point every second, and own choices."""
    today = int(time.time()) // 86400 * 86400
    lines, first = [], today - DAYS * 86400 + 8 * 3600
    for i in range(7 * 3600):
        t = i % 840  # seven minutes up, three waiting, four down
        part, speed = (t / 420, 3.3) if t < 420 else (1, 0) if t < 600 else ((840 - t) / 240, 5.8)
        lat, lon, ele = between(BOTTOM, TOP, part)
        # Turns, and a wide bow: straight down under the cable would be a ride in the gondola.
        side = 0.0001 * math.sin(t / 5) + 0.002 * math.sin(math.pi * part) if t >= 600 else 0
        lines.append(f"({{key}},{i},{(first + i) * 1000},{lat + side + random.gauss(0, 1e-5):.6f},"
                     f"{lon + side + random.gauss(0, 1e-5):.6f},{ele + random.gauss(0, 1):.1f},{speed},5,NULL)")
    into = "INSERT INTO points(session,i,t,lat,lon,ele,speed,acc,hpa) "
    sql = ["BEGIN;"]
    for day in range(DAYS):
        begin = (first + day * 86400) * 1000
        sql.append(f"INSERT INTO sessions(key,id,name,start,end,state) VALUES({900 + day},'day{day}','Day {day}',"
                   f"{begin},{begin + 7 * 3600 * 1000 - 1000},'finished');")
        if day:
            sql.append(f"{into}SELECT {900 + day},i,t+{day * 86400000},lat,lon,ele,speed,acc,hpa FROM points WHERE session=900;")
        else:
            sql += [f"{into}VALUES{','.join(lines[i:i + 400])};".replace("{key}", "900") for i in range(0, len(lines), 400)]
    settings = json.loads(stored("SELECT v FROM kv WHERE k = 'settings'")) | CHOICES
    stop = lambda at, label, feature: {"lat": at[0], "lon": at[1], "label": label, "featureId": feature}
    route = {"name": "Morning round", "by": "", "setAt": 1767000000000,
             "stops": [stop(BOTTOM, "Talstation", None), stop(TOP, "Medrigjochbahn", "w51842448")]}
    kv = {"settings": settings, "routes": {"saved": [route]}}
    if knows_ski_times:
        kv["skiTimes"] = {"from": 510, "to": 930, "days": [1, 6, 7], "lastDay": "2026-12-01"}
    sql += [f"INSERT OR REPLACE INTO kv VALUES('{k}','{json.dumps(v)}');" for k, v in kv.items()]
    said = change("\n".join(sql + ["COMMIT;"]))
    check("a week of days for the old version", not said and len(days()) == DAYS + 1, said[:500])


def kept():
    """What somebody has chosen and planned, wherever this version keeps it."""
    beside = dict(rows("ski.db", "SELECT k, v FROM kv"))
    apart = dict(rows("ski-phone.db", "SELECT k, v FROM kv")) if "ski-phone.db" in adb(
        "shell", "ls", f"/data/data/{APP}/files") else {}
    read = lambda k: json.loads((apart | beside).get(k, "null"))
    settings = (read("settings") or {}) | (read("person") or {})
    place = read("membership") or {}
    return {
        "settings": {k: settings.get(k) for k in ("name", "color", "maxDifficulty", *CHOICES)},
        "routes": read("routes")["saved"], "ski times": read("skiTimes"),
        "place in the group": (place.get("token"), place.get("memberId")),
    }


def contents():
    """All points of the saved days, summed up."""
    return rows("ski.db", "SELECT session, count(*), min(t), max(t), sum(lat), sum(lon), sum(ele), sum(speed) "
                          "FROM points WHERE session IN (SELECT key FROM sessions WHERE state = 'finished') "
                          "GROUP BY session ORDER BY session")


def totals():
    return {name: json.loads(stats or "{}") for name, stats in
            rows("ski.db", "SELECT name, stats FROM sessions WHERE state = 'finished' ORDER BY start")}


def computed():
    """When a day was computed, which, and with which version of the detection."""
    found = change("SELECT at, key, detection FROM probe ORDER BY at;")
    return [(float(a), int(b), int(c)) for a, b, c in (l.split("|") for l in found.split("\n") if l.count("|") == 2)]


def add_heights():
    """The heights of the ground, as they are online for every ski area once a release is out."""
    rows_, south, west = 741, 47.0, 10.4
    cols = round(rows_ * math.cos(math.radians(south + 0.05)))
    out = bytearray([1])

    def number(v):
        while v >= 128:
            out.append(v & 127 | 128)
            v >>= 7
        out.append(v)

    (ax, ay, az), (bx, by, bz) = BOTTOM, TOP
    heights = []
    for row in range(rows_ + 1):
        for col in range(cols + 1):
            lat, lon = south + row * 0.1 / rows_, west + col * 0.1 / cols
            part = ((lat - ax) * (bx - ax) + (lon - ay) * (by - ay)) / ((bx - ax) ** 2 + (by - ay) ** 2)
            heights.append(round(az + (bz - az) * min(1.5, max(-0.5, part))))
    number(0)
    number(len(heights))
    width = cols + 1
    for i, h in enumerate(heights):
        left, below = heights[i - 1] if i % width else None, heights[i - width] if i >= width else None
        guess = (below or 0) if left is None else left if below is None else left + below - heights[i - width - 1]
        off = h - guess
        number(-2 * off - 1 if off < 0 else 2 * off)
    with tempfile.NamedTemporaryFile() as f:
        f.write(gzip.compress(bytes(out)))
        f.flush()
        folder = f"/data/data/{APP}/files/map"
        adb("shell", "mkdir", "-p", f"{folder}/heights")
        adb("push", f.name, f"{folder}/heights/470_104.bin", check=True)
        adb("shell", f"touch {folder}/heights/470_104.bin; chown -R $(stat -c %u:%g {folder}) {folder}/heights; "
                     f"chmod -R 777 {folder}/heights; restorecon -R {folder}")


def longest_gap():
    """Seconds between two points of the recording that is running."""
    t = [r[0] for r in rows("ski.db", "SELECT t FROM points WHERE session = (SELECT max(key) FROM sessions "
                                      "WHERE state = 'recording') ORDER BY i")]
    return max((b - a) / 1000 for a, b in zip(t, t[1:]))


def check_group(when):
    check(f"the group is there {when}", bool(find("Ski day in See")))
    check(f"I see the friends {when}", bool(find("Lena")) and bool(find("Jonas")))
    check(f"the friends see me {when}", seen_since(time.time()))


DAYS = 6
CHOICES = {"theme": "dark", "keepScreenOn": True, "shareLiftTimes": False}
server, token, code, lena = open_group(PHONE)
new_server = os.environ.get("SERVER_OF") == "new"
knows_help = api("GET", "/api/group", token=lena).get("canMessage", False)
if knows_help:
    api("PUT", "/api/me/message", {"kind": "waiting"}, token=token)
    api("PUT", "/api/me/help/a1", {"at": int(time.time() * 1000), "lat": TOP[0], "lon": TOP[1]}, token=lena)
try:
    become_root()
    adb("install", "-r", OLD, check=True)
    adb("shell", "cmd", "location", "set-location-enabled", "true")
    adb("logcat", "-c")
    print("version", installed(), flush=True)
    Skier().start()
    open_app()
    find("With friends", 60)
    join(PHONE, code)
    start_recording()
    print("\n== a day with the old version", flush=True)
    time.sleep(60)
    tap("My day")
    tap("^Stop$")
    tap("End and save", 8)
    time.sleep(5)
    check("a day is saved", len(days()) == 1, days())

    adb("shell", "am", "force-stop", APP)
    knows_ski_times = installed().lstrip("v") >= "0.3"
    fill()
    open_app()
    end = time.time() + 300
    while time.time() < end and change("SELECT count(*) FROM sessions WHERE detection <= 0;").strip() != "0":
        time.sleep(5)
    before, points_before, totals_before = days(), contents(), totals()
    old_detection = stored("SELECT max(detection) FROM sessions")
    check("the old version has computed all days", len(before) == DAYS + 1 and
          all(d == (old_detection,) for d in rows("ski.db", "SELECT detection FROM sessions")), before)
    # Tells of every time a day is computed.
    change("CREATE TABLE probe(at REAL, key INTEGER, detection INTEGER);"
           "CREATE TRIGGER probe AFTER UPDATE OF detection ON sessions BEGIN INSERT INTO probe "
           "VALUES((julianday('now') - 2440587.5) * 86400, new.key, new.detection); END;")
    tap("Together")
    tap("^Start$")
    check("records again", bool(find("Pause", 20)))
    time.sleep(20)
    check_group("before")
    shoot("40-before")
    kept_before = kept()
    print("chosen and planned:", {k: v for k, v in kept_before.items() if "group" not in k}, flush=True)
    if new_server:
        add_heights()

    print("\n== the update, while recording", flush=True)
    n, begin = points(), time.time()
    adb("install", "-r", APK, check=True)
    print("version", installed(), flush=True)
    check("the others see me again without opening the app", seen_since(begin + 5, 90))
    # The points are written every 3 s, and the others may see me before the first of them.
    end = time.time() + 15
    while points() <= n and time.time() < end:
        time.sleep(1)
    check("nothing recorded is lost", points() > n, f"{n}, then {points()}")
    time.sleep(10)
    note = notice(7350)
    # Without a second line while it does not know yet which lift it is.
    check("the notice of the recording is back", bool(note) and bool(note[0]), note)
    print(f"longest gap in the recording: {longest_gap():.0f} s", flush=True)

    print("\n== opened for the first time", flush=True)
    opened = float(adb("shell", "date", "+%s.%N"))
    open_app()
    check("still records", bool(find("Pause", 40)))
    print(f"seen after {float(adb('shell', 'date', '+%s.%N')) - opened:.0f} s", flush=True)
    shoot("41-after")
    if DETECTION == old_detection:
        time.sleep(20)
    end = time.time() + 300
    while DETECTION != old_detection and time.time() < end and len({k for _, k, _ in computed()}) < len(before):
        time.sleep(2)
    done = computed()
    for at, key, detection in done:
        print(f"computed after {at - opened:.1f} s: day {key}, detection {detection}", flush=True)
    # Below zero: once more when the heights of the ground are online.
    if DETECTION == old_detection:
        check("no day is computed again without need", not done, done)
    else:
        check("every day is computed again, once", sorted(k for _, k, _ in done) == [p[0] for p in points_before]
              and all(abs(d) > old_detection for _, _, d in done), len(done))
    check("the days with heights are final", not new_server or all(d > 0 for _, _, d in done))
    print(f"longest gap in the recording: {longest_gap():.0f} s", flush=True)
    check("the days are still there", days() == before, days())
    check("with every point", contents() == points_before)
    after = totals()
    for day in ("Day 0", before[-1][1]):
        print(day, "was", totals_before[day], "\n      is", after[day], flush=True)
    near = lambda a, b: abs(a - b) <= 0.03 * max(a, b, 1)
    check("with nearly the same totals", all(
        near(totals_before[d][k], after[d][k]) for d in after if d.startswith("Day ")
        for k in ("runs", "lifts", "skiM", "down", "max")))
    kept_after = kept()
    for what, was in kept_before.items():
        check(f"the same {what}", was == kept_after[what], "" if was == kept_after[what] or "group" in what else kept_after[what])
    tap("^Together")  # the new version opens on "My day"
    check_group("after")
    check("I see that Lena needs help" if knows_help else "nobody needs help", bool(find("Needs help", 5)) == knows_help)
    tap("History")
    time.sleep(3)
    shoot("42-history")
    tap("My day")
    tap("^Stop$")
    tap("End and save", 8)
    time.sleep(5)
    check("the recording over the update is one day", len(days()) == DAYS + 2, days())
    check("with all of its points", points() > n + 30, f"{n}, then {points()}")
    # Whoever opens the app again does not wait again.
    n = len(computed())
    adb("shell", "am", "force-stop", APP)
    open_app()
    time.sleep(20)
    check("nothing is computed a second time", len(computed()) == n, computed()[n:])

    waiting = [r[0] for r in rows("ski.db", "SELECT key FROM sessions WHERE detection < 0 ORDER BY key")]
    if waiting:
        print("\n== the heights are online later", flush=True)
        adb("shell", "am", "force-stop", APP)
        add_heights()
        open_app()
        end = time.time() + 120
        while time.time() < end and len(computed()) < n + len(waiting):
            time.sleep(2)
        time.sleep(5)
        late = computed()[n:]
        check("every day that waited is computed once more", sorted(k for _, k, _ in late) == waiting
              and all(d > 0 for _, _, d in late), late)
        check("and still has every point", contents()[:len(points_before)] == points_before)
        n = len(computed())
        adb("shell", "am", "force-stop", APP)
        open_app()
        time.sleep(20)
        check("then nothing is computed again", len(computed()) == n, computed()[n:])

    print("\n== by hand with the new version", flush=True)
    tap("Together")
    tap("^Start$")
    check("records by hand", bool(find("Pause", 20)))
    n = points()
    time.sleep(20)
    check("positions arrive", points() - n > 10, points() - n)
    api("PUT", "/api/meet", {"lat": BOTTOM[0], "lon": BOTTOM[1], "label": "Talstation"}, token=lena)
    check("a meeting point arrives", bool(find("Talstation")))
    shoot("43-meet")
    crashes = adb("logcat", "-d", "-b", "crash")
    check("no crash", f"Process: {APP}" not in crashes, crashes[:3000] if APP in crashes else "")
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    server.kill()
print("\nFAILED: " + "; ".join(failed) if failed else "\nAll steps worked")
sys.exit(bool(failed))
