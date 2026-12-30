"""Made-up days, a group, and what the app keeps of both on the phone."""
import hashlib, json, os, re, sqlite3, subprocess, tempfile, time, urllib.request, zipfile

from phone import Phone, adb, shell

APP = "io.github.johannwzk.skitogether"
FILES = f"/data/data/{APP}/files"
HERE, SEEN_BY_PHONE = "http://127.0.0.1:8770", "http://10.0.2.2:8770"
# A gondola and the piste below it in See, Austria. © OpenStreetMap contributors (ODbL)
BOTTOM, TOP = (47.0824, 10.46383, 1037), (47.07336, 10.47671, 1795)


def track(day):
    """Up and down three times, a point every five seconds."""
    points, second = [], 9 * 3600
    for _ in range(3):
        for a, b, steps in ((BOTTOM, TOP, 100), (TOP, TOP, 12), (TOP, BOTTOM, 50), (BOTTOM, BOTTOM, 12)):
            for i in range(steps):
                lat, lon, ele = (x + (y - x) * i / steps for x, y in zip(a, b))
                points.append(f'<trkpt lat="{lat:.6f}" lon="{lon:.6f}"><ele>{ele:.0f}</ele><time>2026-02-0{day}T'
                              f"{second // 3600:02}:{second // 60 % 60:02}:{second % 60:02}Z</time></trkpt>")
                second += 5
    return (f'<gpx version="1.1" xmlns="http://www.topografix.com/GPX/1/1"><trk><name>Day {day}</name>'
            f"<trkseg>{''.join(points)}</trkseg></trk></gpx>")


def database(path):
    """The finished days in a file, and the values beside them."""
    db = sqlite3.connect(path)
    columns = [c[1] for c in db.execute("PRAGMA table_info(sessions)")]
    note = "note" if "note" in columns else "''"
    has_photos = db.execute("SELECT 1 FROM sqlite_master WHERE name = 'photos'").fetchone()
    days = []
    for key, start, end, name, text in db.execute(
            f"SELECT key, start, end, name, {note} FROM sessions WHERE state = 'finished' ORDER BY start"):
        points = db.execute("SELECT t, lat, lon, ele FROM points WHERE session = ? ORDER BY i", (key,)).fetchall()
        photos = db.execute("SELECT data FROM photos WHERE session = ? ORDER BY id", (key,)).fetchall() if has_photos else []
        days.append({"start": start, "end": end, "name": name, "note": text, "points": len(points),
                     "track": hashlib.md5(repr(points).encode()).hexdigest(),
                     "photos": [hashlib.md5(p[0]).hexdigest() for p in photos]})
    return days, dict(db.execute("SELECT k, v FROM kv"))


def pull_database(name="ski.db"):
    """A copy of a database of the app with what is still in its log; None if there is none."""
    folder = tempfile.mkdtemp()
    for file in (name, f"{name}-wal"):
        adb("pull", f"{FILES}/{file}", f"{folder}/{file}")
    path = f"{folder}/{name}"
    return path if os.path.exists(path) else None


def on_phone():
    return database(pull_database())


def private_values():
    """What belongs to this phone and its owner, and lies in a file of its own."""
    path = pull_database("ski-phone.db")
    return dict(sqlite3.connect(path).execute("SELECT k, v FROM kv")) if path else {}


def membership(values):
    return json.loads(values.get("membership", "null"))


def api(path, body=None, token=None):
    request = urllib.request.Request(HERE + path, None if body is None else json.dumps(body).encode(),
                                     {"Content-Type": "application/json"})
    if token:
        request.add_header("Authorization", "Bearer " + token)
    with urllib.request.urlopen(request, timeout=10) as answer:
        return json.load(answer)


def start_server(program):
    return subprocess.Popen([program], env={
        **os.environ, "SKI_PUBLIC_URL": SEEN_BY_PHONE, "SKI_NAME": "Test", "SKI_BIND": "0.0.0.0",
        "SKI_PORT": "8770", "SKI_DATA_DIR": tempfile.mkdtemp(),
    })


def new_group():
    """The group of Jonas, who waits for Alex: his key to it and the code of the invite."""
    group = api("/api/groups", {"groupName": "Ski day", "memberName": "Jonas", "color": 0xF57C00,
                                "expiresAt": int(time.time() + 86400) * 1000})
    return group["token"], group["group"]["inviteCode"]


class SkiPhone(Phone):
    def check(self, what, ok):
        print("ok  " if ok else "BAD ", what, flush=True)
        if not ok:
            self.failed.append(what)

    def same(self, what, before, after, but=()):
        def bare(days):
            return [{k: v for k, v in d.items() if k not in but} for d in days]
        ok = bare(before) == bare(after)
        self.check(f"{what}: {len(after)} days, {sum(d['points'] for d in after)} points", ok)
        if not ok:
            print(" before", before, "\n after ", after, flush=True)

    def wait_until_ready(self):
        """Shortly after the start it cannot save files yet. Then lets us look at the app's
        files; the app itself notices nothing of it."""
        for _ in range(60):
            if "RUNNING_UNLOCKED" in shell("dumpsys user") and shell("ls -d /sdcard/Download").strip() == "/sdcard/Download":
                break
            time.sleep(2)
        time.sleep(20)
        adb("root")
        time.sleep(3)
        adb("wait-for-device")
        adb("logcat", "-c")

    def open_app(self):
        shell(f"am start -W -n {APP}/.MainActivity")
        time.sleep(3)

    def scroll_to(self, pattern):
        for _ in range(12):
            if self.find(pattern, 0) is not None:
                return True
            shell("input swipe 540 1700 540 900 400")
            time.sleep(1)
        self.failed.append(f"not on the page: {pattern}")
        self.shoot("missing")
        return False

    def choose(self, file):
        """In Android's own list of files."""
        time.sleep(3)
        self.shoot("chooser")
        if self.find(re.escape(file[:24]), 5) is None:
            self.tap("Show roots")
            self.tap("^Downloads?$")
        self.tap("^" + re.escape(file))
        self.tap("(?i)^(select|open)$", 2, needed=False)

    def just_me(self):
        """The first start of somebody without a group, up to the app itself."""
        self.open_app()
        self.tap("^Just me", 60)
        self.tap("^Up to red$")
        self.tap("^Later$")

    def join_group(self, code, first=True):
        """Alex follows an invite. Only the [first] time the app asks what they like to ski."""
        # A slow phone would lose an invite that comes while the app is still starting.
        self.expect("^Just me|^Together", "the app did not start", 60)
        shell(f"am start -W -a android.intent.action.VIEW -d 'skitogether://join?server={SEEN_BY_PHONE}\\&code={code}' {APP}")
        self.expect("Join .Ski day", "the invite did not open", 40)
        self.tap_field("Your name")
        shell("input text Alex")
        self.back()
        self.tap("^Join$")
        self.tap("^Up to red$", 25 if first else 5, needed=first)
        self.tap("^Later$", 25 if first else 5, needed=first)

    def import_days(self):
        """Three days, as files from another app."""
        path = f"{tempfile.mkdtemp()}/old-ski-days.zip"
        with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
            for day in (3, 4, 5):
                z.writestr(f"{day}.gpx", track(day))
        adb("push", path, "/sdcard/Download/old-ski-days.zip", check=True)
        self.tap("^History")
        self.tap("Import")
        self.choose("old-ski-days.zip")
        # The first releases only said it, in other words and for a few seconds.
        self.expect("3 days (added|imported)|Day 5", "the days did not come into the app", 60)
        self.tap("^Done$", 3, needed=False)
        time.sleep(3)
        days = on_phone()[0]
        self.check("three days to begin with", len(days) == 3 and all(d["points"] > 500 for d in days))
        return days

    def finish(self, server=None):
        """Keeps the log and says how it went, as the exit code."""
        if f"Process: {APP}" in adb("logcat", "-d", "-b", "crash"):
            self.failed.append("the app crashed")
        with open(f"{self.pictures}/logcat.txt", "w") as f:
            f.write(adb("logcat", "-d"))
        if server:
            server.kill()
        print("FAILED: " + "; ".join(self.failed) if self.failed else "All steps worked", flush=True)
        return bool(self.failed)
