#!/usr/bin/env python3
"""Checks on an emulator that recording starts and ends by itself in the ski
times: with the app gone, in deep sleep, after a restart, and that the phone
says so when it is not allowed to.

Usage: ski_times.py <apk built from ski_times_probe.dart> - <folder for logs> <day|nothing|days|restart|missing|rough>
"""
import json, re, subprocess, sys, tempfile, time

from emulator import *

PART = sys.argv[4]
RECORDER, STARTED, TAP = 7350, 7355, 7356


class Mover(Skier):
    moving = True

    def fix(self, p, knots):
        adb("emu", "geo", "fix", f"{p[1]:.6f}", f"{p[0]:.6f}", f"{p[2]:.0f}", "10", str(knots))
        adb("emu", "sensor", "set", "pressure", f"{1013.25 * (1 - p[2] / 44330) ** 5.2559:.2f}")

    def run(self):
        up, wait, down = 170, 15, 90
        i, p = 0, self.bottom
        while True:
            t = i % (up + wait + down)
            if not self.moving:
                knots = 0
            elif t < up:
                p, knots = between(self.bottom, self.top, t / up), 16
            elif t < up + wait:
                p, knots = self.top, 0
            else:
                p, knots = between(self.top, self.bottom, (t - up - wait) / down), 30
            i += self.moving
            try:
                self.fix(p, knots)
            except subprocess.SubprocessError:
                pass  # while it restarts
            time.sleep(1)


def phone_time():
    """Seconds since 1970, and the minute of the day there."""
    s, h, m = adb("shell", "date '+%s %H %M'").split()
    return int(s), int(h) * 60 + int(m)


def set_up(minutes, length, without=None, days=range(1, 8), skip=False):
    """The app freshly installed, with ski times that begin in some minutes."""
    adb("shell", "pm", "clear", APP)
    for p in {"ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION", "ACCESS_BACKGROUND_LOCATION", "POST_NOTIFICATIONS"} - {without}:
        adb("shell", "pm", "grant", APP, "android.permission." + p)
    adb("shell", "dumpsys", "deviceidle", "whitelist", "+" + APP)
    # Android deletes the alarms of an app that was cleared, on a phone that has just
    # started only half a minute later.
    adb("shell", "am", "wait-for-broadcast-idle", timeout=180)
    open_app()
    time.sleep(8)
    _, minute = phone_time()
    begin = minute + minutes
    order = f"/data/data/{APP}/files/order"
    with tempfile.NamedTemporaryFile("w") as f:
        json.dump({"from": begin, "to": begin + length, "days": list(days), "skip": skip}, f)
        f.flush()
        adb("push", f.name, order, check=True)
    adb("shell", "chown", adb("shell", "stat", "-c", "%u:%g", f"/data/data/{APP}/files").strip(), order)
    adb("shell", "restorecon", order)
    adb("shell", "mv", order, order + ".json")
    time.sleep(4)
    now, minute = phone_time()
    midnight = now - minute * 60 - int(adb("shell", "date", "+%S"))
    print("ski times", rows("ski.db", "SELECT * FROM kv WHERE k LIKE 'skiTimes%'"), "alarm", alarm(), flush=True)
    check("nothing recorded before", sessions() == [])
    return midnight + begin * 60, midnight + (begin + length) * 60


def alarm():
    """When the phone will wake the app, and how."""
    dump = adb("shell", "dumpsys", "alarm")
    found = re.findall(rf"RTC_WAKEUP #\d+: Alarm\{{[^\n]*{APP}.*?origWhen=(\S+ \S+)[^\n]*window=(\S+)[^\n]*", dump, re.S)
    return found


def sessions():
    return rows("ski.db", "SELECT start, state FROM sessions ORDER BY start")


def points():
    return stored("SELECT count(*) FROM points") or 0


def runs():
    return "isForeground=true" in adb("shell", "dumpsys", "activity", "services", APP)


def notice(id):
    dump = adb("shell", "dumpsys", "notification", "--noredact")
    record = re.search(rf"NotificationRecord\([^\n]*pkg={APP}[^\n]*id={id} .*?(?=\n    NotificationRecord|\n  \n|\Z)", dump, re.S)
    return record and tuple((re.search(p, record[0]) or ["", ""])[1] for p in (
        r"android\.title=\S+ \((.*?)\)\n", r"android\.text=\S+ \((.*?)\)\n", r"channel=(\w+)"))


def wait(what, test, until, step=2):
    """Waits for something until a moment of the phone's clock."""
    while True:
        now, _ = phone_time()
        if test():
            check(what, True)
            return now
        if now > until:
            check(what, False)
            return now
        time.sleep(step)


def sleep_until(moment):
    time.sleep(max(0, moment - phone_time()[0]))


def swipe_away():
    adb("shell", "input", "keyevent", "KEYCODE_HOME")
    time.sleep(2)
    if task := re.search(rf"taskId=(\d+): {APP}", adb("shell", "am", "stack", "list")):
        adb("shell", "am", "stack", "remove", task[1])
    time.sleep(2)


def kill():
    before = alarm()
    if pid := adb("shell", "pidof", APP).strip():
        adb("shell", "kill", "-9", pid)
    time.sleep(3)
    check("its alarm stays", alarm() == before != [], f"{before} {alarm()}")
    check("the app is gone", not adb("shell", "pidof", APP).strip())


def deep_sleep():
    adb("shell", "input", "keyevent", "KEYCODE_SLEEP")
    adb("shell", "dumpsys", "battery", "unplug")
    print("doze:", adb("shell", "dumpsys", "deviceidle", "force-idle").strip(), flush=True)


def wake_up():
    adb("shell", "dumpsys", "deviceidle", "unforce")
    adb("shell", "dumpsys", "battery", "reset")
    adb("shell", "input", "keyevent", "KEYCODE_WAKEUP")
    adb("shell", "wm", "dismiss-keyguard")


def restart():
    adb("reboot")
    time.sleep(15)
    subprocess.run(["adb", "wait-for-device"], timeout=200)
    while adb("shell", "getprop", "sys.boot_completed").strip() != "1":
        time.sleep(2)
    booted, _ = phone_time()
    become_root()
    return booted


def started(begin, within=20):
    wait("recording starts by itself", lambda: sessions(), begin + within)
    if found := sessions():
        check("at the right time", 0 <= found[0][0] / 1000 - begin <= within, f"{found[0][0] / 1000 - begin:.1f} s later")
    time.sleep(5)
    check("the service runs", runs())
    before = points()
    time.sleep(30)
    n = points() - before
    check("positions are recorded", n > 10, f"{n} in 30 s")


def ended(earliest, latest):
    now = wait("recording ends by itself", lambda: not runs(), latest, step=10)
    check("not too early", now >= earliest, f"{(now - earliest) / 60:.1f} min after the earliest moment")


def day():
    begin, end = set_up(3, 3)
    swipe_away()
    kill()
    deep_sleep()
    started(begin)
    print("notice", notice(STARTED))
    check("a notice tells about it, in the language chosen",
          (notice(STARTED) or [""])[0] == "Aufzeichnung gestartet")
    sleep_until(end + 100)
    before = points()
    time.sleep(30)
    check("goes on after the end while skiing", runs() and points() > before + 10, f"{points() - before} points")
    mover.moving = False
    rest = phone_time()[0]
    print("standing still from now on", flush=True)
    time.sleep(60)
    move_clock(52)
    # The last run or lift may have ended a little before.
    ended(rest + 57 * 60, rest + 64 * 60)
    print("sessions", sessions(), points(), "points")
    check("the day is kept", [state for _, state in sessions()] == ['finished'])
    end = stored("SELECT end FROM sessions") / 1000
    check("without the hour of rest", abs(end - rest) < 240, f"{end - rest:.0f} s after the last move")
    print("next alarm", alarm(), flush=True)

    print("\n== the next day", flush=True)
    mover.moving = True
    wake_up()
    adb("shell", "settings", "put", "global", "auto_time", "0")
    adb("shell", "cmd", "alarm", "set-time", str((begin + 86400 - 70) * 1000))
    time.sleep(15)  # a changed clock wakes the app, which sets its alarm again
    print("clock", adb("shell", "date").strip(), "alarm", alarm(), flush=True)
    kill()
    deep_sleep()
    wait("starts again", lambda: len(sessions()) == 2, begin + 86400 + 20)
    time.sleep(5)
    check("the service runs", runs())
    before = points()
    time.sleep(20)
    check("positions are recorded", points() - before > 7, f"{points() - before} in 20 s")


def nothing():
    mover.moving = False
    begin, end = set_up(2, 2)
    swipe_away()  # the process may live on
    deep_sleep()
    started(begin)
    move_clock(53)
    ended(begin + 59.5 * 60, begin + 64 * 60)
    check("a day without skiing leaves nothing", sessions() == [], f"{sessions()} {points()} points")
    check("and no notice", not notice(STARTED) and not notice(TAP))
    time.sleep(45)
    check("does not start again", not runs() and sessions() == [])
    wake_up()
    open_app()
    time.sleep(15)
    check("nor when the app is opened", not runs() and sessions() == [])


def days():
    """Days that were not chosen, and today skipped before it began."""
    def quiet(what):
        check(what, not sessions() and not runs() and not notice(TAP) and not notice(STARTED))

    def date(days):
        return adb("shell", "date", "-d", f"@{phone_time()[0] + days * 86400}", "+%F").strip()

    print("== not one of the chosen days", flush=True)
    in_three_days = (int(adb("shell", "date", "+%u")) + 2) % 7 + 1
    set_up(-1, 30, days=[in_three_days])
    check("the next alarm is on the chosen day", [a[0][:10] for a in alarm()] == [date(3)], alarm())
    quiet("nothing starts within the hours")

    print("\n== skipped before it begins", flush=True)
    begin, _ = set_up(2, 30, skip=True)
    check("the next alarm is tomorrow", [a[0][:10] for a in alarm()] == [date(1)], alarm())
    swipe_away()
    kill()
    sleep_until(begin + 10)
    quiet("nothing starts at the time")
    adb("shell", "settings", "put", "global", "auto_time", "0")
    adb("shell", "cmd", "alarm", "set-time", str((begin + 60) * 1000))
    time.sleep(15)
    check("a changed clock woke the app", bool(adb("shell", "pidof", APP).strip()))
    quiet("and it starts nothing either")
    open_app()
    time.sleep(12)
    quiet("nor does opening the app")


def after_restart():
    print("== begins after the restart", flush=True)
    begin, _ = set_up(4, 30)
    booted = restart()
    print(f"restarted {begin - booted} s before", alarm(), flush=True)
    adb("shell", "input", "keyevent", "KEYCODE_SLEEP")
    started(begin)

    print("\n== restarts while recording", flush=True)
    before = points()
    booted = restart()
    wait("recording goes on by itself", lambda: runs() and points() > before + 5, booted + 180)
    check("in the same session", len(sessions()) == 1, sessions())

    print("\n== begins while restarting", flush=True)
    begin, _ = set_up(2, 30)
    sleep_until(begin - 8)
    booted = restart()
    print(f"restarted {booted - begin} s after", flush=True)
    wait("recording starts by itself", lambda: sessions() and runs(), max(begin, booted) + 180)
    before = points()
    time.sleep(30)
    check("positions are recorded", points() - before > 10, f"{points() - before} in 30 s")


def missing():
    begin, _ = set_up(2, 30, without="ACCESS_BACKGROUND_LOCATION")
    swipe_away()
    kill()
    deep_sleep()
    wait("a notice asks to start it", lambda: notice(TAP), begin + 20)
    print("notice", notice(TAP))
    check("in the language chosen", (notice(TAP) or [""])[0] == "Tippen, um aufzuzeichnen")
    check("nothing pretends to record", sessions() == [] and not runs())
    wake_up()
    time.sleep(3)
    adb("shell", "cmd", "statusbar", "expand-notifications")
    time.sleep(2)
    shoot("tap-to-start")
    tap(notice(TAP)[0] if notice(TAP) else "Tippen")
    wait("tapping it starts recording", lambda: sessions() and runs(), phone_time()[0] + 30)
    time.sleep(3)
    check("the notice is gone", not notice(TAP))

    print("\n== the permission is taken away while recording", flush=True)
    for p in "ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION":
        adb("shell", "pm", "revoke", APP, "android.permission." + p)
    time.sleep(10)
    open_app()
    time.sleep(10)
    check("the app opens", bool(find("points")))


def rough():
    """Only the rough location allowed, or location switched off: nothing can be recorded."""
    nothing = "Es wird nichts aufgezeichnet"

    def says(id, title, text=""):
        found = notice(id) or ("", "")
        return found[0] == title and text in found[1]

    def blocked(why, until):
        wait("the recorder says that nothing is recorded, and why", lambda: says(RECORDER, nothing, why), until)
        wait("so does a loud notice", lambda: says(STARTED, nothing, why), until)
        print("notices", notice(RECORDER), notice(STARTED), flush=True)

    def goes_on():
        before = points()
        until = phone_time()[0] + 90
        wait("then it records without another tap", lambda: points() > before + 10, until)
        wait("and says so", lambda: says(STARTED, "Aufzeichnung gestartet") and not says(RECORDER, nothing), until)

    begin, _ = set_up(2, 40, without="ACCESS_FINE_LOCATION")
    swipe_away()
    kill()
    deep_sleep()
    blocked("Nur ungefährer Standort", begin + 40)
    time.sleep(60)
    check("and goes on saying it", says(RECORDER, nothing) and says(STARTED, nothing) and points() == 0, f"{points()} points")
    wake_up()
    time.sleep(3)
    adb("shell", "cmd", "statusbar", "expand-notifications")
    time.sleep(2)
    shoot("nothing-recorded")
    adb("shell", "cmd", "statusbar", "collapse")

    print("\n== the exact location is allowed", flush=True)
    adb("shell", "pm", "grant", APP, "android.permission.ACCESS_FINE_LOCATION")
    goes_on()

    print("\n== location is switched off and on", flush=True)
    adb("shell", "cmd", "location", "set-location-enabled", "false")
    blocked("Standort ist ausgeschaltet", phone_time()[0] + 90)
    adb("shell", "cmd", "location", "set-location-enabled", "true")
    goes_on()

    print("\n== the exact location is taken away while recording", flush=True)
    adb("shell", "pm", "revoke", APP, "android.permission.ACCESS_FINE_LOCATION")
    # Android ends the app then; at the latest the guard brings the recorder back.
    blocked("Nur ungefährer Standort", phone_time()[0] + 12 * 60)
    check("the day is still there", len(sessions()) == 1 and points() > 20, f"{sessions()} {points()} points")


adb("wait-for-device")
become_root()
print("clock", adb("shell", "date").strip(), flush=True)
install()
mover = Mover()
mover.start()
try:
    {"day": day, "nothing": nothing, "days": days, "restart": after_restart, "missing": missing, "rough": rough}[PART]()
    crashes = adb("logcat", "-d", "-b", "crash")
    check("no crash", f"Process: {APP}" not in crashes, crashes[:3000] if APP in crashes else "")
finally:
    for name, command in {"logcat": ["logcat", "-d"], "alarms": ["shell", "dumpsys", "alarm"],
                          "notifications": ["shell", "dumpsys", "notification", "--noredact"]}.items():
        with open(f"{OUT}/{name}.txt", "w") as f:
            f.write(adb(*command))
print("\nFAILED: " + "; ".join(failed) if failed else "\nAll steps worked")
sys.exit(bool(failed))
