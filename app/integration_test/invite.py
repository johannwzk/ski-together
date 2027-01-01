#!/usr/bin/env python3
"""Goes the way of a friend who gets an invite, with pictures of every step.

First without the app: from the link to the page, the download, Android's questions and
into the group. Then with the app: while it is open, recording, in another group or closed.
At the end a zip of old days goes through Android's file chooser.

Needs an app built with 127.0.0.1 as the host of its invite links, see invite.yml.

Usage: invite.py <apk> <server binary> <folder for pictures>
"""
import http.server, json, os, re, subprocess, sys, tempfile, threading, time, urllib.request, zipfile

from phone import Phone, adb, shell, words

APK, SERVER, OUT = sys.argv[1:4]
APP = "io.github.johannwzk.skitogether"
# The phone reaches both through adb. Browsers trust this address like https.
HERE, STORE = "http://127.0.0.1:8770", "http://127.0.0.1:8771"
phone = Phone(OUT)


def api(method, path, body=None, token=None):
    request = urllib.request.Request(HERE + path, method=method)
    request.add_header("Content-Type", "application/json")
    if token:
        request.add_header("Authorization", "Bearer " + token)
    with urllib.request.urlopen(request, None if body is None else json.dumps(body).encode(), timeout=10) as answer:
        return json.load(answer)


class Group:
    def __init__(self, name, host):
        made = api("POST", "/api/groups", {"groupName": name, "memberName": host, "color": 0xF57C00,
                                           "expiresAt": int(time.time() + 86400) * 1000})
        self.token, self.code = made["token"], made["group"]["inviteCode"]
        self.link = f"{HERE}/j/{self.code}"

    def alex(self):
        members = api("GET", "/api/group", token=self.token)["members"]
        return next((m for m in members if m["name"] == "Alex"), None)

    def host_stands_near(self):
        """The one who invited is 100 m up the piste, and their phone tells so."""
        while True:
            api("POST", "/api/position", {"lat": 47.0820, "lon": 10.4650, "ele": 1055, "accuracy": 8, "speed": 0,
                                          "battery": 80, "time": int(time.time() * 1000)}, self.token)
            time.sleep(10)


class Download(http.server.BaseHTTPRequestHandler):
    """Sends the app the way GitHub does."""

    def do_GET(self):
        with open(APK, "rb") as f:
            data = f.read()
        self.send_response(200)
        self.send_header("Content-Type", "application/vnd.android.package-archive")
        self.send_header("Content-Disposition", "attachment; filename=ski-together.apk")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


def stand_still():
    step = 0
    while True:
        step += 1
        subprocess.run(["adb", "emu", "geo", "fix", f"{10.4638 + step % 9 * 1e-5:.6f}", "47.0824", "1037", "10", "1"],
                       capture_output=True)
        time.sleep(1)


def old_days():
    """A zip of three made-up days."""
    path = f"{tempfile.mkdtemp()}/old-ski-days.zip"
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as z:
        for day in (3, 4, 5):
            points = "".join(
                f'<trkpt lat="{47.0824 - i % 300 * 3e-5:.6f}" lon="{10.4638 + i % 300 * 4e-5:.6f}">'
                f"<ele>{1037 + i % 300 * 2.5:.0f}</ele><time>2026-02-0{day}T{9 + i // 720:02}:{i // 12 % 60:02}:{i * 5 % 60:02}Z</time></trkpt>"
                for i in range(2000))
            z.writestr(f"days/{day}.GPX", f'<gpx version="1.1" xmlns="http://www.topografix.com/GPX/1/1">'
                                          f"<trk><name>Day {day}</name><trkseg>{points}</trkseg></trk></gpx>")
        z.writestr("days/ticket.txt", "not a track")
    return path


def prepare_browser():
    """The browser has been used before: no welcome pages."""
    print(shell("dumpsys package com.android.chrome | grep versionName"), flush=True)
    shell("am set-debug-app --persistent com.android.chrome")
    shell("echo 'chrome --disable-fre --no-default-browser-check --no-first-run' > /data/local/tmp/chrome-command-line")
    shell("pm grant com.android.chrome android.permission.POST_NOTIFICATIONS")


def install_from_page():
    """Taps what is offered until the app is there."""
    choices = [
        ("(?i)^(download anyway|keep)$", "download"),
        ("(?i)^settings$", "settings"),
        ("(?i)^(install|install anyway|update)$", "install"),
        ("(?i)^(accept & continue|no thanks|got it|use without an account|continue|allow)$", "browser"),
        ("^Open( ski-together.apk)?$", "open"),
    ]
    quiet = time.time() + 90
    again = time.time() + 30
    while time.time() < quiet:
        if phone.front() == APP:
            return True
        seen = phone.nodes()
        source = [n for n in seen if re.search("(?i)allow from this source", words(n))]
        if source:
            phone.shoot("unknown-apps")
            phone.taps.append("Allow from this source")
            phone.touch(source[0])
            phone.shoot("unknown-apps-allowed")
            if phone.find("(?i)allow from this source", 0) is not None:
                phone.taps.append("Back")
                phone.back()
            quiet = time.time() + 60
            continue
        for pattern, name in choices:
            hit = [n for n in seen if re.search(pattern, words(n))]
            if hit:
                phone.shoot(name)
                print("tap", words(hit[0]), flush=True)
                phone.taps.append(words(hit[0]))
                phone.touch(hit[0])
                quiet = time.time() + 60
                again = None
                break
        else:
            if again and time.time() > again:
                print("nothing happened, tapping Download again", flush=True)
                phone.shoot("nothing-happened")
                phone.tap("^Download$", 2, needed=False)
                again = None
            time.sleep(1)
    print("stuck:", phone.front(), phone.screen(), flush=True)
    phone.shoot("stuck")
    phone.failed.append("the app could not be installed from the page")
    return False


def without_app(group):
    phone.open_link(group.link)
    phone.expect("^Join$", "the page did not open", 60)
    phone.shoot("page")
    phone.tap("^Join$")
    phone.expect("Get the app", "Join leads nowhere without the app")
    phone.shoot("page-get")
    phone.tap("^Download$")
    phone.shoot("after-get")
    if not install_from_page():
        adb("install", "-r", APK, check=True)
        shell(f"am start -n {APP}/.MainActivity")
    phone.shoot("first-look")
    phone.expect("Join .Ski day", "the app did not find the invite by itself", 40)
    phone.shoot("invite-found")
    # Closed before answering: the app has to ask again.
    shell(f"am force-stop {APP}; am start -n {APP}/.MainActivity")
    phone.expect("Join .Ski day", "the invite is lost when the app is closed before the answer", 40)
    phone.tap_field("Your name")
    shell("input text Alex")
    time.sleep(1)
    phone.shoot("name")
    phone.tap("^Join$")
    phone.expect("What do you like to ski", "not asked for the hardest piste")
    phone.shoot("joined")
    print("TAPS from the link to the group:", len(phone.taps), phone.taps, flush=True)
    if not group.alex():
        phone.failed.append("not in the group")
    phone.tap("^Up to red$")
    phone.expect("Get ready", "the phone is not made ready")


def on_the_map(group):
    """Both see each other."""
    phone.expect("km/h", "no position of my own", 60)
    time.sleep(12)
    phone.shoot("group-on-map")
    phone.expect("Jonas", "the friend is missing")
    phone.expect_not("No position yet", "the friend's position is missing")
    if not (group.alex() or {}).get("position"):
        phone.failed.append("the friend does not see my position")


def closed_by_android():
    """Android closes the app in the background, and shows it again as if nothing was."""
    phone.home()
    time.sleep(3)
    shell(f"am kill {APP}")
    time.sleep(2)
    if shell(f"pidof {APP}").strip():
        phone.failed.append("the app could not be closed as Android does it")
    shell(f"am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -n {APP}/.MainActivity")


def with_app(first):
    print(shell(f"pm set-app-links --package {APP} 1 127.0.0.1; pm get-app-links {APP}"), flush=True)

    phone.tap("History")
    phone.open_link(first.link)
    phone.shoot("same-group-again")
    if phone.front() != APP:
        phone.failed.append("the link did not open the app")
    if phone.find("Join .Ski day", 3) is not None:
        phone.failed.append("asked to join the group it is in")
        phone.tap("^Not now$")
    phone.expect("Tell your friends", "the link does not lead to the friends")

    second = Group("Chalet crew", "Mia")
    phone.home()
    phone.open_link(second.link)
    phone.expect("Join .Chalet crew", "no question for the second group while recording")
    phone.shoot("other-group-while-recording")
    phone.tap("^Join$")
    time.sleep(12)
    phone.shoot("in-other-group")
    if first.alex():
        phone.failed.append("still in the first group")
    if not (second.alex() or {}).get("position"):
        phone.failed.append("the second group does not see the position")
    phone.expect("Pause", "the recording ended with the change of group")

    phone.tap("^Stop$")
    phone.tap("End and save", 8, needed=False)
    phone.shoot("stopped")
    third = Group("Sunday skiers", "Tom")
    shell(f"am force-stop {APP}")
    phone.open_link(third.link)
    phone.expect("Join .Sunday skiers", "no question when the app was closed")
    phone.shoot("closed-app")
    phone.tap("Not now")
    phone.shoot("not-now")
    closed_by_android()
    phone.expect("^History", "the app did not open again", 40)
    if phone.find("Join .Sunday skiers", 8) is not None:
        phone.failed.append("asked again after the answer")
        phone.tap("^Not now$")

    phone.open_link(f"{HERE}/j/AAAAAAAA")
    phone.expect("not valid any more", "nothing said about an ended invite")
    phone.shoot("old-invite")
    phone.open_link(third.link)
    phone.expect("Join .Sunday skiers", "the ended invite hides the next one")
    phone.shoot("next-invite")
    closed_by_android()
    phone.expect("Join .Sunday skiers", "the invite is lost when Android closes the app", 40)
    phone.tap("^Not now$")

    # Links of other servers go through the page.
    shell(f"pm set-app-links --package {APP} 0 127.0.0.1")
    phone.open_link(third.link)
    phone.shoot("page-with-app")
    phone.tap("^Join$")
    phone.expect("Join .Sunday skiers", "the button on the page did not open the app")
    phone.shoot("from-page")
    phone.tap("Not now")


def import_days():
    adb("push", old_days(), "/sdcard/Download/old-ski-days.zip", check=True)
    phone.tap("History")
    phone.tap("Import")
    time.sleep(3)
    phone.shoot("chooser")
    if phone.find("old-ski-days", 5) is None:
        phone.tap("Show roots")
        phone.tap("^Downloads?$")
        phone.shoot("chooser-downloads")
    phone.tap("^old-ski-days.zip$")
    phone.tap("(?i)^(select|open)$", 2, needed=False)
    phone.expect("3 days added", "the old days were not imported", 60)
    phone.shoot("imported")
    phone.expect("ticket.txt", "the unreadable file is not named", 2)
    phone.tap("^Done$")
    phone.shoot("history")


threading.Thread(target=http.server.ThreadingHTTPServer(("127.0.0.1", 8771), Download).serve_forever, daemon=True).start()
server = subprocess.Popen([SERVER], env={
    **os.environ, "SKI_PUBLIC_URL": HERE, "SKI_NAME": "Test", "SKI_PORT": "8770",
    "SKI_DATA_DIR": tempfile.mkdtemp(), "SKI_APP_URL": f"{STORE}/ski-together.apk",
})
time.sleep(2)
# Shortly after the start the phone cannot save downloads yet.
for _ in range(60):
    if "RUNNING_UNLOCKED" in shell("dumpsys user") and shell("ls -d /sdcard/Download").strip() == "/sdcard/Download":
        break
    time.sleep(2)
time.sleep(20)
try:
    for port in ("8770", "8771"):
        adb("reverse", f"tcp:{port}", f"tcp:{port}", check=True)
    prepare_browser()
    shell("cmd location set-location-enabled true")
    adb("logcat", "-c")
    threading.Thread(target=stand_still, daemon=True).start()
    group = Group("Ski day", "Jonas")
    threading.Thread(target=group.host_stands_near, daemon=True).start()
    without_app(group)
    phone.get_ready()
    phone.shoot("ready")
    on_the_map(group)
    with_app(group)
    import_days()
    if f"Process: {APP}" in adb("logcat", "-d", "-b", "crash"):
        phone.failed.append("the app crashed")
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    server.kill()
print("FAILED: " + "; ".join(phone.failed) if phone.failed else "All steps worked")
sys.exit(bool(phone.failed))
