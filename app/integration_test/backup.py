#!/usr/bin/env python3
"""Saves a backup, loses everything and brings it back, through Android's own dialogs.

Three made-up days come into the last release, which is also in a group. The new version is
installed over it, saves a backup, and is then cleared like a new phone. After every step the
days on the phone are compared point by point: none is lost, changed or there twice. The file
must not hold what lets somebody into the group.

Usage: backup.py <apk of the last release> <apk> <server binary> <folder for pictures>
"""
import os, re, struct, sys, tempfile, time, zipfile, zlib

from days import *

OLD_APK, APK, SERVER, OUT = sys.argv[1:5]
phone = SkiPhone(OUT)
check, same, scroll_to = phone.check, phone.same, phone.scroll_to


def photo():
    """A plain blue picture."""
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    path = f"{tempfile.mkdtemp()}/blue.png"
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", 640, 480, 8, 2, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress((b"\0" + b"\x20\x60\xc0" * 640) * 480)) + chunk(b"IEND", b""))
    return path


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
    phone.choose(os.path.basename(file))
    phone.expect(expected, f"{name}: not said {expected!r}", 60)
    phone.shoot(name)
    phone.tap("^Done$")
    time.sleep(3)


server = start_server(SERVER)
phone.wait_until_ready()
try:
    print("--- the last release", flush=True)
    adb("install", "-r", OLD_APK, check=True)
    phone.open_app()
    code = new_group()[1]
    phone.join_group(code)
    before = phone.import_days()
    token = membership(on_phone()[1])["token"]
    phone.shoot("last-release")

    print("--- the update", flush=True)
    shell(f"am force-stop {APP}")
    adb("install", "-r", APK, check=True)
    phone.open_app()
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
    scroll_to("^Restore backup$")
    restore(file, "already there", "nothing-new")
    same("restored over the same days", full, on_phone()[0])

    print("--- a new phone", flush=True)
    print(shell(f"pm clear {APP}"), flush=True)
    phone.just_me()
    check("the app is empty", on_phone()[0] == [])
    phone.tap("^History")
    phone.shoot("empty")
    restore(file, "3 days added", "restored", button="Import days")
    phone.shoot("days-are-back")
    same("on the new phone", full, on_phone()[0])
    phone.expect("Day 5", "the days are not shown after the restore")
    check("no group came along", not membership(private_values()))

    print("--- twice", flush=True)
    phone.tap("^Settings$")
    scroll_to("^Restore backup$")
    restore(file, "already there", "twice")
    same("restored a second time", full, on_phone()[0])
    shell(f"am force-stop {APP}")
    phone.open_app()
    phone.tap("^History")
    phone.expect("Day 5", "the days are not shown after closing the app")
    phone.tap("Day 5")
    time.sleep(4)
    scroll_to("Fresh snow")
    phone.shoot("day-is-back")
    same("after closing the app", full, on_phone()[0])
finally:
    failed = phone.finish(server)
sys.exit(failed)
