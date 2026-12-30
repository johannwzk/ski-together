#!/usr/bin/env python3
"""Takes away what the app needs, one thing after the other, and puts it right the way
the app offers it, with pictures of every step.

First the first start of somebody who says "Later" to everything. Then each permission,
before Start and while recording: is the warning there, does its button open the right
page, is it gone afterwards?

Usage: allowed.py <apk> <folder for pictures>
"""
import re, subprocess, sys, threading, time

from phone import Phone, adb, shell, words

APK, OUT = sys.argv[1:3]
APP = "io.github.johannwzk.skitogether"
API = int(shell("getprop ro.build.version.sdk"))
P = "android.permission."
phone = Phone(OUT)

SEVERAL = "Not everything is allowed yet"
# Android adds "Tab 1 of 3" on a line of its own.
TOGETHER, MY_DAY = "(?m)^Together$", "(?m)^My day$"


def forget(permission):
    """As if it had never been asked for."""
    shell(f"pm revoke {APP} {P}{permission}; pm clear-permission-flags {APP} {P}{permission} user-set user-fixed")


def notifications(on):
    """Before Android 13 there is only a switch in the settings."""
    shell(f"am start -W -a android.settings.APP_NOTIFICATION_SETTINGS --es android.provider.extra.APP_PACKAGE {APP}")
    time.sleep(1)
    switch = next((n for n in phone.nodes() if n.get("checkable") == "true"), None)
    if switch is None:
        phone.failed.append("no switch for notifications")
    elif (switch.get("checked") == "true") != on:
        phone.touch(switch)


def no_notifications():
    if API >= 33:
        forget("POST_NOTIFICATIONS")
    else:
        notifications(False)


def no_location():
    for permission in ("ACCESS_BACKGROUND_LOCATION", "ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION"):
        forget(permission)


# Name, how to take it away, the warning, and what its button has to lead to.
ISSUES = [
    ("notifications", no_notifications, "Notifications are off",
     "(?i)send you notifications" if API >= 33 else "(?i)notifications"),
    ("battery", lambda: shell(f"cmd deviceidle whitelist -{APP}"), "Battery saving may stop",
     "(?i)always run in background|ignore battery"),
    ("background", lambda: forget("ACCESS_BACKGROUND_LOCATION"), "not allowed all the time", "(?i)allow all the time"),
    ("switched-off", lambda: shell("cmd location set-location-enabled false"), "Location is switched off",
     "(?i)use location|^location$"),
    ("location", no_location, "(?m)Location is not allowed$", "(?i)while using the app"),
]
if API >= 31:
    ISSUES.insert(3, ("precise", lambda: forget("ACCESS_FINE_LOCATION"), "Only rough location", "(?i)precise"))

ANSWERS = [
    "(?i)^(while using the app|allow all the time|change to precise location|allow)$",
    "(?i)^use location",
    "(?i)^all .*notifications",
    "(?i)^show notifications",
    "(?i)^(ok|turn on)$",
]


def stand_still():
    step = 0
    while True:
        step += 1
        subprocess.run(["adb", "emu", "geo", "fix", f"{10.4638 + step % 9 * 1e-5:.6f}", "47.0824", "1037", "10", "1"],
                       capture_output=True)
        time.sleep(1)


def allow_all():
    for permission in ("ACCESS_COARSE_LOCATION", "ACCESS_FINE_LOCATION", "ACCESS_BACKGROUND_LOCATION",
                       *(["POST_NOTIFICATIONS"] if API >= 33 else [])):
        shell(f"pm grant {APP} {P}{permission}")
    shell(f"cmd deviceidle whitelist +{APP}; cmd location set-location-enabled true")
    if API < 33:
        notifications(True)


def come_back():
    """Leaves the app and opens it again. It runs on, unless Android closed it meanwhile."""
    phone.home()
    time.sleep(1)
    shell(f"am start -W -n {APP}/.MainActivity")
    time.sleep(3)


def asked():
    """Android's own question or page is on the screen."""
    return phone.front() != APP or phone.find("(?i)^(don.t allow|deny|no thanks)$", 0) is not None


def back():
    """The app is there and nothing is asked any more. Its next question may take Android some
    seconds, and nothing at all is on the screen until then."""
    for _ in range(3):
        time.sleep(1.5)
        if asked() or not phone.screen():
            return False
    return True


def answer(name):
    """Says yes to everything until the app is back."""
    for _ in range(10):
        if back():
            return
        if not asked():
            continue
        phone.shoot(f"{name}-question")
        page = phone.front() == "com.android.settings" or phone.find("(?i)allow only while using", 0) is not None
        done = any(phone.tap(p, 0, needed=False) for p in ANSWERS)
        if page and asked():
            phone.shoot(f"{name}-answered")
            phone.back()
        elif not done and not page:
            time.sleep(2)
    phone.failed.append(f"{name}: no way back to the app")
    phone.shoot(f"{name}-stuck")
    come_back()


def gone(warning, what):
    end = time.time() + 12
    while time.time() < end:
        seen = phone.screen()
        if seen and not any(re.search(warning, w) for w in seen):
            return
    phone.failed.append(f"{what}: the warning stays")
    phone.shoot("still-there")


def one_by_one(when):
    for name, take_away, warning, place in ISSUES:
        what = f"{when}, {name}"
        print("---", what, flush=True)
        take_away()
        come_back()
        # Android closes an app that loses its location, and alone it opens on My day.
        phone.tap(TOGETHER)
        if not phone.expect(warning, f"{what}: no warning on Together", 15):
            phone.shoot(f"{when}-{name}-missing")
            allow_all()
            come_back()
            continue
        phone.shoot(f"{when}-{name}-together")
        phone.tap(MY_DAY)
        phone.expect(warning, f"{what}: no warning on My day", 8)
        phone.shoot(f"{when}-{name}-my-day")
        phone.tap("^Fix$")
        phone.expect(place, f"{what}: the button leads somewhere else", 8)
        answer(f"{when}-{name}")
        gone(warning, what)
        phone.shoot(f"{when}-{name}-fixed")
        allow_all()
        come_back()


def first_start():
    shell(f"am start -W -n {APP}/.MainActivity")
    phone.tap("^Just me", 60)
    phone.expect("What do you like to ski", "not asked for the hardest piste")
    phone.shoot("hardest-piste")
    phone.tap("^Up to red$")
    phone.expect("Get ready", "no list")
    phone.shoot("list")
    phone.tap("^Later$")
    phone.expect(SEVERAL, "nothing reminds of what is missing")
    phone.expect_not("^Fix$", "the reminder is not small")
    phone.shoot("small")
    shell(f"am force-stop {APP}")
    come_back()
    phone.expect_not("^Fix$", "asked loudly again after a restart")
    phone.expect_not("What do you like", "asked for the hardest piste again")
    phone.shoot("small-after-restart")
    # From the small line through the list, until everything has its tick.
    phone.tap(SEVERAL)
    phone.shoot("list-again")
    phone.tap("^Allow$")
    answer("list")
    gone(SEVERAL, "the list")
    phone.shoot("all-allowed")


def refused():
    """No is an answer: the app does not push somebody on into the settings."""
    print("--- refused", flush=True)
    if API >= 33:
        no_notifications()
        come_back()
        for time_ in ("first", "second"):
            phone.tap("^Fix$")
            phone.tap("(?i)^don.t allow$", 10)
            left_alone("Notifications are off", f"{time_} no")
        allow_all()
    forget("ACCESS_BACKGROUND_LOCATION")
    come_back()
    phone.tap("^Fix$")
    phone.expect("(?i)allow all the time", "no page to refuse on", 8)
    phone.shoot("no-page")
    phone.back()
    left_alone("not allowed all the time", "left the page")
    print(shell(f"dumpsys package {APP} | grep BACKGROUND_LOCATION"), flush=True)
    # Android 12 takes that for a last no. Who asks again gets at least to the app's page.
    # Closed first, because notifications() leaves its own page open there.
    shell("am force-stop com.android.settings")
    phone.tap("^Fix$")
    time.sleep(3)
    phone.shoot("asked-again")
    if phone.front() == APP:
        phone.failed.append("left the page, asked again: the button does nothing")
    phone.back()
    left_alone("not allowed all the time", "left again")
    allow_all()
    come_back()


def left_alone(warning, what):
    time.sleep(3)
    phone.shoot(what.replace(" ", "-"))
    if phone.front() != APP:
        phone.failed.append(f"{what}: sent on into the settings")
        come_back()
    phone.expect(warning, f"{what}: the warning is gone", 8)


def refused_for_good():
    """Android asks no more, so only its settings are left."""
    print("--- refused for good", flush=True)
    no_notifications()
    shell(f"pm set-permission-flags {APP} {P}POST_NOTIFICATIONS user-set user-fixed")
    come_back()
    phone.tap("^Fix$")
    time.sleep(2)
    phone.shoot("refused-page")
    if phone.front() == APP:
        phone.failed.append("refused for good: the button does nothing")
    answer("refused")
    gone("Notifications are off", "refused for good")
    phone.shoot("refused-fixed")
    allow_all()
    come_back()


def list_with_ticks():
    """Allowed in the phone's settings while the list is open."""
    print("--- ticks", flush=True)
    shell(f"cmd deviceidle whitelist -{APP}")
    forget("ACCESS_BACKGROUND_LOCATION")
    no_notifications()
    come_back()
    phone.shoot("several")
    if not phone.expect(SEVERAL, "several missing things do not share one warning"):
        return
    phone.tap("^Fix$")
    phone.shoot("ticks-none")
    shell(f"cmd deviceidle whitelist +{APP}")
    come_back()
    phone.shoot("ticks-one")
    allow_all()
    come_back()
    phone.expect("^Done$", "the list does not notice that everything is allowed")
    phone.shoot("ticks-all")
    phone.tap("^Done$")
    gone(SEVERAL, "ticks")


adb("install", "-r", APK, check=True)
shell("cmd location set-location-enabled true")
adb("logcat", "-c")
threading.Thread(target=stand_still, daemon=True).start()
try:
    first_start()
    allow_all()
    come_back()
    list_with_ticks()
    if API >= 33:
        refused_for_good()
    one_by_one("before")
    phone.tap(TOGETHER)
    phone.tap("^Start$")
    phone.expect("^Pause$", "not recording")
    one_by_one("recording")
    phone.tap(TOGETHER)
    phone.expect("^Pause$", "the recording ended on the way")
    phone.shoot("end")
    # Last, because Android 12 does not forget a no.
    refused()
    if f"Process: {APP}" in adb("logcat", "-d", "-b", "crash"):
        phone.failed.append("the app crashed")
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
print("FAILED: " + "; ".join(phone.failed) if phone.failed else "All steps worked")
sys.exit(bool(phone.failed))
