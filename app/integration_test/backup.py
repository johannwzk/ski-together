#!/usr/bin/env python3
"""Saves a backup, loses everything and brings it back, through Android's own dialogs.

Three made-up days come into the last release, which is also in a group. The new version is
installed over it, saves a backup, and is then cleared like a new phone. After every step the
days on the phone are compared point by point: none is lost, changed or there twice. The file
must not hold what lets somebody into the group.

Usage: backup.py <apk of the last release> <apk> <server binary> <folder for pictures>
"""
import hashlib, json, os, re, sqlite3, struct, subprocess, sys, tempfile, time, urllib.request, zipfile, zlib

from phone import Phone, adb, shell

OLD_APK, APK, SERVER, OUT = sys.argv[1:5]
APP = "io.github.johannwzk.skitogether"
HERE, SEEN_BY_PHONE = "http://127.0.0.1:8770", "http://10.0.2.2:8770"
# A gondola and the piste below it in See, Austria. © OpenStreetMap contributors (ODbL)
BOTTOM, TOP = (47.0824, 10.46383, 1037), (47.07336, 10.47671, 1795)
phone = Phone(OUT)


def check(what, ok):
    print("ok  " if ok else "BAD ", what, flush=True)
    if not ok:
        phone.failed.append(what)


# ---- made-up things to bring along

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


def old_days():
    path = f"{tempfile.mkdtemp()}/old-ski-days.zip"
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for day in (3, 4, 5):
            z.writestr(f"{day}.gpx", track(day))
    return path


def photo():
    """A plain blue picture."""
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    path = f"{tempfile.mkdtemp()}/blue.png"
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 640, 480, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress((b"\0" + b"\x20\x60\xc0" * 640) * 480)) + chunk(b"IEND", b""))
    return path


# ---- what the phone holds

def database(path):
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


def on_phone():
    """The database of the app with what is still in its log."""
    folder = tempfile.mkdtemp()
    for name in ("ski.db", "ski.db-wal"):
        adb("pull", f"/data/data/{APP}/files/{name}", f"{folder}/{name}")
    return database(f"{folder}/ski.db")


def same(what, before, after, but=()):
    def bare(days):
        return [{k: v for k, v in d.items() if k not in but} for d in days]
    ok = bare(before) == bare(after)
    check(f"{what}: {len(after)} days, {sum(d['points'] for d in after)} points", ok)
    if not ok:
        print(" before", before, "\n after ", after, flush=True)


# ---- hands

def open_app():
    shell(f"am start -W -n {APP}/.MainActivity")
    time.sleep(3)


def scroll_to(pattern):
    for _ in range(12):
        if phone.find(pattern, 0) is not None:
            return True
        shell("input swipe 540 1700 540 900 400")
        time.sleep(1)
    phone.failed.append(f"not on the page: {pattern}")
    phone.shoot("missing")
    return False


def choose(file):
    """In Android's own list of files."""
    time.sleep(3)
    phone.shoot("chooser")
    if phone.find(re.escape(file[:24]), 5) is None:
        phone.tap("Show roots")
        phone.tap("^Downloads?$")
    phone.tap("^" + re.escape(file))
    phone.tap("(?i)^(select|open)$", 2, needed=False)


def just_me():
    """The first start of somebody without a group, up to the app itself."""
    open_app()
    phone.tap("^Just me", 60)
    phone.tap("^Up to red$")
    phone.tap("^Later$")


def join_group():
    group = json.load(urllib.request.urlopen(urllib.request.Request(
        HERE + "/api/groups", json.dumps({"groupName": "Ski day", "memberName": "Jonas", "color": 0xF57C00,
                                          "expiresAt": int(time.time() + 86400) * 1000}).encode(),
        {"Content-Type": "application/json"}), timeout=10))
    code = group["group"]["inviteCode"]
    shell(f"am start -W -a android.intent.action.VIEW -d 'skitogether://join?server={SEEN_BY_PHONE}\\&code={code}' {APP}")
    phone.expect("Join .Ski day", "the invite did not open", 40)
    phone.tap_field("Your name")
    shell("input text Alex")
    phone.back()
    phone.tap("^Join$")
    phone.tap("^Up to red$")
    phone.tap("^Later$")
    return code


def add_note_and_photo():
    adb("push", photo(), "/sdcard/Pictures/blue.png", check=True)
    shell("am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Pictures/blue.png")
    shell("content call --uri content://media --method scan_volume --arg external_primary")
    phone.tap("Day 5")
    time.sleep(5)
    phone.shoot("day")
    scroll_to("^Write a note$")
    phone.tap("^Write a note$")
    time.sleep(2)
    shell("input text Fresh%ssnow")
    phone.back()
    phone.shoot("note")
    phone.tap("^Save$")
    phone.expect("Fresh snow", "the note is not shown")
    scroll_to("^Add photos$")
    phone.tap("^Add photos$")
    time.sleep(5)
    phone.shoot("photo-picker")
    phone.tap("(?i)^(photo|image) ?(taken|,|on)|blue.png")
    phone.shoot("photo-chosen")
    phone.tap("(?i)^(add|done|select|open)( \\(1\\))?$")
    time.sleep(4)
    phone.shoot("note-and-photo")


def share_picture():
    for _ in range(12):
        if phone.find("^Share this day$", 0) is not None:
            break
        shell("input swipe 540 900 540 1700 200")
    phone.tap("^Share this day$")
    time.sleep(5)
    phone.shoot("recap")
    phone.tap("^Share picture$")
    time.sleep(4)
    phone.shoot("share-sheet")
    check("Android offers to share the picture", phone.front() != APP)
    phone.back()
    if phone.find("^Share picture$", 3) is not None:
        phone.back()
    phone.back()


def save_backup():
    phone.tap("^History")
    phone.tap("^Settings$")
    scroll_to("^Save backup$")
    phone.shoot("settings")
    phone.tap("^Save backup$")
    time.sleep(4)
    phone.shoot("save-dialog")
    phone.tap("(?i)^save$")
    phone.expect("Backup saved|Last backup", "not said that the backup is saved", 40)
    phone.shoot("saved")
    found = shell("find /sdcard/ -name 'ski-together-backup*' 2>/dev/null").split()
    check(f"one backup among the person's files: {found}", len(found) == 1)
    return found[0]


def look_into(file, days, group):
    """What somebody could read who gets the file."""
    local = f"{tempfile.mkdtemp()}/backup.zip"
    adb("pull", file, local, check=True)
    with zipfile.ZipFile(local) as z:
        check(f"the file holds only the database: {z.namelist()}", z.namelist() == ["ski-together.db"])
        content = z.read("ski-together.db")
    print("backup of", os.path.getsize(local), "bytes", flush=True)
    path = f"{tempfile.mkdtemp()}/inside.db"
    with open(path, "wb") as f:
        f.write(content)
    inside, values = database(path)
    same("the days in the file", days, inside)
    check(f"only settings and routes besides: {sorted(values)}", set(values) <= {"settings", "routes"})
    for what, secret in group.items():
        check(f"the file does not hold the {what}", secret.encode() not in content)


def restore(file, expected, name, button="Restore backup"):
    phone.tap(f"^{button}$")
    choose(os.path.basename(file))
    phone.expect(expected, f"{name}: not said {expected!r}", 60)
    phone.shoot(name)
    phone.tap("^Done$")
    time.sleep(3)


server = subprocess.Popen([SERVER], env={
    **os.environ, "SKI_PUBLIC_URL": SEEN_BY_PHONE, "SKI_NAME": "Test", "SKI_BIND": "0.0.0.0",
    "SKI_PORT": "8770", "SKI_DATA_DIR": tempfile.mkdtemp(),
})
# Shortly after the start the phone cannot save files yet.
for _ in range(60):
    if "RUNNING_UNLOCKED" in shell("dumpsys user") and shell("ls -d /sdcard/Download").strip() == "/sdcard/Download":
        break
    time.sleep(2)
time.sleep(20)
try:
    # Only to look at the app's database; the app itself notices nothing of it.
    adb("root")
    time.sleep(3)
    adb("wait-for-device")
    adb("logcat", "-c")
    adb("push", old_days(), "/sdcard/Download/old-ski-days.zip", check=True)

    print("--- the last release", flush=True)
    adb("install", "-r", OLD_APK, check=True)
    open_app()
    code = join_group()
    phone.tap("^History")
    phone.tap("Import")
    choose("old-ski-days.zip")
    phone.expect("3 days added", "the days did not come into the last release", 60)
    phone.tap("^Done$")
    time.sleep(3)
    before, values = on_phone()
    check("three days to begin with", len(before) == 3 and all(d["points"] > 500 for d in before))
    token = json.loads(values["membership"])["token"]
    phone.shoot("last-release")

    print("--- the update", flush=True)
    shell(f"am force-stop {APP}")
    adb("install", "-r", APK, check=True)
    open_app()
    phone.tap("^History")
    phone.expect("Day 5", "the days are not shown after the update", 40)
    phone.shoot("updated")
    same("after the update", before, on_phone()[0])

    print("--- a note, a photo, the picture of the day", flush=True)
    add_note_and_photo()
    share_picture()
    full = on_phone()[0]
    same("nothing else changed", before, full, but=("note", "photos"))
    check("the note is kept", full[-1]["note"] == "Fresh snow")
    check("the photo is kept", len(full[-1]["photos"]) == 1)

    print("--- the backup", flush=True)
    file = save_backup()
    look_into(file, full, {"key of the group": token, "code of the invite": code})
    restore(file, "already there", "nothing-new")
    same("restored over the same days", full, on_phone()[0])

    print("--- a new phone", flush=True)
    print(shell(f"pm clear {APP}"), flush=True)
    just_me()
    check("the app is empty", on_phone()[0] == [])
    phone.tap("^History")
    phone.shoot("empty")
    restore(file, "3 days added", "restored", button="Import days")
    phone.shoot("days-are-back")
    same("on the new phone", full, on_phone()[0])
    phone.expect("Day 5", "the days are not shown after the restore")
    check("no group came along", not json.loads(on_phone()[1].get("membership", "null")))

    print("--- twice", flush=True)
    phone.tap("^Settings$")
    scroll_to("^Restore backup$")
    restore(file, "already there", "twice")
    same("restored a second time", full, on_phone()[0])
    shell(f"am force-stop {APP}")
    open_app()
    phone.tap("^History")
    phone.expect("Day 5", "the days are not shown after closing the app")
    phone.tap("Day 5")
    time.sleep(4)
    scroll_to("Fresh snow")
    phone.shoot("day-is-back")
    same("after closing the app", full, on_phone()[0])

    if f"Process: {APP}" in adb("logcat", "-d", "-b", "crash"):
        phone.failed.append("the app crashed")
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    server.kill()
print("FAILED: " + "; ".join(phone.failed) if phone.failed else "All steps worked")
sys.exit(bool(phone.failed))
