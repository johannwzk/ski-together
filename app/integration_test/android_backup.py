#!/usr/bin/env python3
"""Android's own backup, with the transport it brings for tests: from phone to phone, and as it
goes to Google. Days come to the new phone, the group does not, and too many photos or maps
must not keep the days from being saved.

Usage: android_backup.py <apk> <server binary> <folder for pictures>
"""
import gzip, io, os, re, sqlite3, sys, tarfile, tempfile, time

from days import *

APK, SERVER, OUT = sys.argv[1:4]
MB = 1 << 20
phone = SkiPhone(OUT)
check, same = phone.check, phone.same


def add_photos(day, count, size):
    """Puts photos into the closed app. Nobody looks at them, only their size matters."""
    shell(f"am force-stop {APP}")
    path = pull_database()
    db = sqlite3.connect(path)
    key, = db.execute("SELECT key FROM sessions WHERE name = ? AND state = 'finished'", (day,)).fetchone()
    with db:
        for _ in range(count):
            db.execute("INSERT INTO photos(session, added, data) VALUES(?, 0, ?)", (key, os.urandom(size)))
        db.execute("UPDATE sessions SET note = 'Fresh snow' WHERE key = ?", (key,))
    db.execute("PRAGMA wal_checkpoint(TRUNCATE)")
    db.close()
    adb("push", path, "/data/local/tmp/ski.db", check=True)
    # Into the file that is there, so that it still belongs to the app.
    shell(f"cat /data/local/tmp/ski.db > {FILES}/ski.db; rm -f {FILES}/ski.db-wal {FILES}/ski.db-shm")


def to_background():
    """Used once and put away. Android saves nothing of an app that was never opened."""
    phone.open_app()
    phone.tap("^History")
    phone.expect("Day 5", "the days are not shown", 40)
    phone.home()
    time.sleep(15)


def from_phone_to_phone(yes):
    shell(f"settings put secure backup_local_transport_parameters 'is_device_transfer={str(yes).lower()}'")
    time.sleep(2)


def back_up():
    said = shell(f"bmgr backupnow {APP}")
    print(said, flush=True)
    return re.search(rf"{APP} with result: (.*)", said)[1].strip()


def look_into(secrets):
    """What left the phone: the names of the files, and none of the secrets in any of them."""
    found = shell(f"find /data -path '*localtransport*' -name {APP} 2>/dev/null").split()
    print("saved at", found, flush=True)
    local = f"{tempfile.mkdtemp()}/saved"
    adb("pull", found[0], local, check=True)
    print("saved:", os.path.getsize(local), "bytes", flush=True)
    names = []
    with open(local, "rb") as f:
        whole = f.read()
    with tarfile.open(fileobj=io.BytesIO(whole)) as tar:
        for member in tar:
            if not member.isfile():
                continue
            name = member.name.split(f"apps/{APP}/")[-1]
            if name.startswith("_"):
                continue  # About the app itself.
            names.append(name)
            content = tar.extractfile(member).read()
            if content[:2] == b"\x1f\x8b":
                content = gzip.decompress(content)
            for what, secret in secrets.items():
                if secret.encode() in content:
                    check(f"{names[-1]} does not hold the {what}", False)
    for what, secret in secrets.items():
        check(f"the backup does not hold the {what}", secret.encode() not in whole)
    print(names, flush=True)
    return names


def new_phone(expected):
    """Installs the app anew, which brings back what was saved before it is first opened."""
    adb("uninstall", APP, check=True)
    adb("install", APK, check=True)
    for by_hand in (False, True):
        if by_hand:
            print("Android did not restore by itself", shell(f"bmgr restore 1 {APP}"), flush=True)
        for _ in range(15):
            files = shell(f"ls {FILES}").split()
            if expected in files:
                time.sleep(3)
                files = shell(f"cd {FILES} && find . -type f").split()
                print("restored:", files, flush=True)
                return files
            time.sleep(2)
    check(f"{expected} is restored", False)
    return []


def secrets_of(code):
    mine = membership(private_values())
    check("in the group", bool(mine))
    return {"key of the group": mine["token"], "code of the invite": code, "own id": mine["memberId"],
            "name of the group": "Ski day", "name of a friend": "Jonas", "own name": "Alex", "server": "10.0.2.2"}


def group_stays_behind():
    check("no group came along", not membership(private_values()))
    phone.tap("^Together")
    phone.expect("^Ski with friends", "a group is still shown")
    phone.expect_not("Jonas", "a friend is still shown")
    phone.shoot("no-group")


server = start_server(SERVER)
phone.wait_until_ready()
try:
    print(shell("bmgr enable true; bmgr transport com.android.localtransport/.LocalTransport; bmgr list transports"),
          flush=True)
    adb("install", APK, check=True)
    code = new_group()[1]
    phone.open_app()
    phone.join_group(code)
    phone.import_days()
    add_photos("Day 5", 2, MB)
    to_background()
    days = on_phone()[0]
    check("two photos and a note", len(days[-1]["photos"]) == 2 and days[-1]["note"] == "Fresh snow")

    print("--- from phone to phone", flush=True)
    from_phone_to_phone(True)
    check("saved", back_up() == "Success")
    names = look_into(secrets_of(code))
    check("only the days", set(names) <= {"f/ski.db", "f/ski.db-wal"} and "f/ski.db" in names)
    files = new_phone("ski.db")
    check("nothing else is restored", all(re.match(r"\./ski\.db(-wal|-shm)?$", f) for f in files))
    phone.open_app()
    phone.tap("^History", 60)
    phone.expect("Day 5", "the days are not shown on the new phone")
    phone.shoot("from-phone-to-phone")
    same("from phone to phone, with photos", days, on_phone()[0])
    group_stays_behind()

    print("--- to Google, with more photos and maps than it takes", flush=True)
    code = new_group()[1]
    phone.join_group(code, first=False)
    add_photos("Day 4", 40, MB)
    owner = shell(f"stat -c %u:%g {FILES}").strip()
    shell(f"mkdir -p {FILES}/filler; dd if=/dev/urandom of={FILES}/filler/map bs=1048576 count=30; chown -R {owner} {FILES}/filler")
    to_background()
    days = on_phone()[0]
    check("42 photos", sum(len(d["photos"]) for d in days) == 42)
    # The whole database is too much. Without this, the next step would prove nothing.
    result = back_up()
    check(f"the limit is there: {result}", result != "Success")
    from_phone_to_phone(False)
    to_background()
    check("saved all the same", back_up() == "Success")
    names = look_into(secrets_of(code))
    check("three days and the settings", len(names) == 4 and all(n.startswith("f/saved/") for n in names))
    files = new_phone("saved")
    check("nothing else is restored", len(files) == 4 and all(f.startswith("./saved/") for f in files))
    phone.open_app()
    phone.tap("^History", 60)
    phone.expect("Day 5", "the days are not shown on the new phone", 40)
    phone.shoot("from-google")
    same("from Google, all but the photos", days, on_phone()[0], but=("photos",))
    group_stays_behind()

    print("--- the next one, from the new phone", flush=True)
    to_background()
    check("saved again", back_up() == "Success")
    check("the same files", sorted(look_into({})) == sorted(names))
finally:
    failed = phone.finish(server)
sys.exit(failed)
