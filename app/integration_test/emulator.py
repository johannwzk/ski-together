"""What the scripts here share: an emulator used by tapping on it,
moving like a skier, and a group with two friends on a local server.

All are called with: <apk> <server binary> <folder for pictures>
"""
import asyncio, atexit, json, os, random, re, sqlite3, subprocess, sys, tempfile, threading, time, urllib.request
import xml.etree.ElementTree as ET

APK, SERVER, OUT = sys.argv[1:4]
APP = "io.github.johannwzk.skitogether"
HERE = "http://127.0.0.1:8770"
PHONE = "http://10.0.2.2:8770"  # the same server, seen from the emulator
PROXY = "http://10.0.2.2:8771"  # and through Network
os.makedirs(OUT, exist_ok=True)

# A gondola and the piste below it in See, Austria. © OpenStreetMap contributors (ODbL)
BOTTOM, TOP = (47.0824, 10.46383, 1037), (47.07336, 10.47671, 1795)
failed = []


def adb(*args, check=False, timeout=90):
    done = subprocess.run(["adb", *args], capture_output=True, timeout=timeout)
    if check and done.returncode:
        raise RuntimeError(done.stderr.decode())
    return done.stdout.decode(errors="replace")


def api(method, path, body=None, token=None):
    request = urllib.request.Request(HERE + path, method=method)
    request.add_header("Content-Type", "application/json")
    if token:
        request.add_header("Authorization", "Bearer " + token)
    data = None if body is None else json.dumps(body).encode()
    with urllib.request.urlopen(request, data, timeout=10) as answer:
        return json.load(answer)


def shoot(name):
    time.sleep(1)
    with open(f"{OUT}/{name}.png", "wb") as f:
        f.write(subprocess.run(["adb", "exec-out", "screencap", "-p"], capture_output=True).stdout)
    print("picture", name, flush=True)


def nodes():
    # Without the old one, a reading that failed would pass for a new one.
    said = adb("shell", "rm -f /sdcard/ui.xml; uiautomator dump /sdcard/ui.xml 2>&1")
    try:
        seen = list(ET.fromstring(adb("exec-out", "cat", "/sdcard/ui.xml")).iter("node"))
    except ET.ParseError:
        print("the screen cannot be read:", said.strip(), flush=True)
        return []
    # The emulator's own home screen sometimes hangs and its message covers the app.
    hung = [words(n) for n in seen if "isn't responding" in words(n)]
    if hung:
        print(hung, flush=True)
        if "Ski Together" in hung[0]:
            if "the app hung" not in failed:
                # Tells what each thread waited for, also those of Android.
                adb("pull", "/data/anr", f"{OUT}/anr")
            failed.append("the app hung")
            if failed.count("the app hung") == 5:
                raise RuntimeError("The app still hangs")
        for n in seen:
            if words(n) == ("Wait" if "Ski Together" in hung[0] else "Close app"):
                x1, y1, x2, y2 = box(n)
                adb("shell", "input", "tap", str((x1 + x2) // 2), str((y1 + y2) // 2))
                time.sleep(2)
        return []
    return seen


def words(node):
    # Before Android 15 the label of an empty field is not listed.
    field = "(field)" if node.get("class") == "android.widget.EditText" else None
    return " ".join(filter(None, (node.get("text"), node.get("content-desc"), node.get("hint"), field)))


def find(pattern, seconds=25):
    end = time.time() + seconds
    while True:
        seen = nodes()
        hits = [n for n in seen if re.search(pattern, words(n))]
        if hits:
            # The innermost match: buttons lie inside panels that repeat their text.
            x1, y1, x2, y2 = min((box(n) for n in hits), key=lambda b: (b[2] - b[0]) * (b[3] - b[1]))
            return (x1 + x2) // 2, (y1 + y2) // 2
        if time.time() > end:
            print("on screen:", [words(n) for n in seen if words(n)], flush=True)
            return None


def box(node):
    return tuple(map(int, re.findall(r"\d+", node.get("bounds"))))


def tap(pattern, seconds=25, needed=True):
    at = find(pattern, seconds)
    if at:
        adb("shell", "input", "tap", str(at[0]), str(at[1]))
        time.sleep(1.5)
    elif needed:
        failed.append(f"nothing to tap: {pattern}")
        shoot(f"missing-{len(failed)}")
    return bool(at)


def gone(pattern, seconds=10):
    """Waits until nothing on the screen reads like this any more, such as a sheet that is closing."""
    end = time.time() + seconds
    while time.time() < end:
        seen = nodes()  # empty when the screen could not be read
        if seen and not any(re.search(pattern, words(n)) for n in seen):
            return True
    return False


def between(a, b, part):
    return [x + (y - x) * part for x, y in zip(a, b)]


class Skier(threading.Thread):
    """Moves the emulator: up the gondola, a short wait, down again, and so on."""

    daemon = True
    bottom, top = BOTTOM, TOP
    moving = True

    def run(self):
        up, wait, down = 170, 15, 90
        i = 0
        while True:
            i += self.moving
            t = i % (up + wait + down)
            # The app trusts the speed the GPS reports, here in knots.
            if t < up:
                p, knots = between(self.bottom, self.top, t / up), 16
            elif t < up + wait:
                p, knots = self.top, 0
            else:
                p, knots = between(self.top, self.bottom, (t - up - wait) / down), 30
            knots *= self.moving
            subprocess.run(["adb", "emu", "geo", "fix", f"{p[1]:.6f}", f"{p[0]:.6f}", f"{p[2]:.0f}", "10", str(knots)],
                           capture_output=True)
            # Phones with a pressure sensor take height changes from it.
            pressure = 1013.25 * (1 - p[2] / 44330) ** 5.2559
            subprocess.run(["adb", "emu", "sensor", "set", "pressure", f"{pressure:.2f}"], capture_output=True)
            time.sleep(1)


class Friend(threading.Thread):
    daemon = True

    def __init__(self, token, activity, a, b, seconds):
        super().__init__()
        self.token, self.activity, self.a, self.b, self.seconds = token, activity, a, b, seconds

    def run(self):
        begin = time.time()
        while True:
            part = (time.time() - begin) % self.seconds / self.seconds
            lat, lon, ele = between(self.a, self.b, part)
            now = int(time.time() * 1000)
            try:
                api("POST", "/api/position", {
                    "lat": lat, "lon": lon, "ele": ele, "time": now, "speed": 5, "accuracy": 5,
                    "battery": 60, "activity": {**self.activity, "since": now - int(part * self.seconds * 1000)},
                }, self.token)
            except OSError as e:
                print("friend:", e)
            time.sleep(5)


def start_server(address, data):
    server = subprocess.Popen([SERVER], env={
        **os.environ, "SKI_PUBLIC_URL": address, "SKI_NAME": "Test", "SKI_BIND": "0.0.0.0",
        "SKI_PORT": "8770", "SKI_DATA_DIR": data,
    })
    server.data = data
    time.sleep(2)
    return server


def open_group(address):
    """Starts the server and a group with friends. The phone reaches it at [address]."""
    server = start_server(address, tempfile.mkdtemp())
    group = api("POST", "/api/groups", {
        "groupName": "Ski day in See", "memberName": "Jonas", "color": 0xF57C00,
        "expiresAt": int(time.time() + 86400) * 1000})
    code = group["group"]["inviteCode"]
    lena = api("POST", "/api/join", {"code": code, "memberName": "Lena", "color": 0xD81B9A})
    Friend(group["token"], {"kind": "skiing", "featureName": "11"}, TOP, BOTTOM, 200).start()
    Friend(lena["token"], {"kind": "lift", "featureId": "w51842448", "featureName": "Medrigjochbahn"},
           BOTTOM, TOP, 300).start()
    return server, group["token"], code, lena["token"]


def install():
    adb("install", "-r", APK, check=True)
    adb("shell", "cmd", "location", "set-location-enabled", "true")
    adb("logcat", "-c")


def open_app():
    adb("shell", "am", "start", "-W", "-n", f"{APP}/.MainActivity")


def swipe_away():
    """What the launcher calls when the card of the app is swiped away."""
    task = re.search(rf"taskId=(\d+): {APP}", adb("shell", "am", "stack", "list"))
    if task:
        adb("shell", "am", "stack", "remove", task[1])
        time.sleep(3)


def open_link(address, code):
    adb("shell", f"am start -W -a android.intent.action.VIEW -d 'skitogether://join?server={address}&code={code}' {APP}"
        .replace("&", "\\&"))


def join(address, code):
    open_link(address, code)
    find("Join .Ski day", 30)
    shoot("02-join")
    for _ in range(4):  # a slow emulator loses what is typed before the keyboard is up
        if not tap("Your name|[(]field[)]", 5, needed=False):
            break
        time.sleep(2)
        adb("shell", "input", "text", "Alex")
        if find("Alex", 5):
            adb("shell", "input", "keyevent", "KEYCODE_BACK")
            break
    tap("^Join$")
    find("Get ready")


def start_recording():
    # The app asks for everything on one page; Android's own pages follow and
    # differ between versions.
    for i in range(14):
        seen = " | ".join(words(n) for n in nodes())
        if re.search("Pause", seen):
            break
        if re.search("Location permission", seen):
            tap("(?i)allow all the time", 2, needed=False)
            adb("shell", "input", "keyevent", "KEYCODE_BACK")
        elif not (tap("(?i)^while using the app$", 0, needed=False) or tap("(?i)^allow$", 0, needed=False)
                  or tap("^Up to red$", 0, needed=False) or tap("^Start$", 0, needed=False)):
            time.sleep(3)
        shoot(f"05-getting-ready-{i:02}")
    if not find("Pause", 20):
        failed.append("not recording")


class Network(threading.Thread):
    """Lies between phone and server, counts the requests and spoils the connection."""

    daemon = True
    mode = "good"

    def __init__(self):
        super().__init__()
        self.requests = []  # (time, method and path)
        self.bytes = {}  # both ways, by the request before
        self.live_at = 0  # when the phone last got something over the WebSocket

    def run(self):
        asyncio.run(self.serve())

    async def serve(self):
        async with await asyncio.start_server(self.connected, "0.0.0.0", 8771) as s:
            await s.serve_forever()

    async def connected(self, phone_in, phone_out):
        lost, asked = [self.mode == "slow" and random.random() < 0.2], [""]
        server_in, server_out = await asyncio.open_connection("127.0.0.1", 8770)
        await asyncio.gather(self.pipe(phone_in, server_out, lost, asked, True), self.pipe(server_in, phone_out, lost, asked, False))

    async def pipe(self, source, target, lost, asked, from_phone):
        try:
            while data := await source.read(4096):
                if from_phone and (m := re.match(rb"(GET|POST|PATCH|PUT|DELETE) \S+", data)):
                    asked[0] = m[0].decode()
                    self.requests.append((time.time(), asked[0]))
                self.bytes[asked[0]] = self.bytes.get(asked[0], 0) + len(data)
                if self.mode == "silent":
                    lost[0] = True  # and stays so, like a connection after a tunnel
                if self.mode == "slow":
                    await asyncio.sleep(random.uniform(0.5, 1.5) + len(data) / 4000)
                if not lost[0]:
                    target.write(data)
                    await target.drain()
                    if not from_phone and asked[0] == "GET /api/ws":
                        self.live_at = time.time()
        except OSError:
            pass
        finally:
            target.close()

    def since(self, begin):
        return [r for t, r in self.requests if t >= begin]


def check(what, ok, detail=""):
    print("ok   " if ok else "FAIL ", what, detail, flush=True)
    if not ok:
        failed.append(what)


def flight_mode(on):
    adb("shell", "cmd", "connectivity", "airplane-mode", "enable" if on else "disable")


def stored(query, file="ski.db"):
    """One value from the app's database. What does not belong to the days is in ski-phone.db."""
    row = rows(file, query)
    return row[0][0] if row else None


def rows(file, query):
    """Copying a database is not atomic, so it tries again."""
    for _ in range(5):
        with tempfile.TemporaryDirectory() as d:
            for f in (file, f"{file}-wal"):
                data = subprocess.run(["adb", "exec-out", "cat", f"/data/data/{APP}/files/{f}"], capture_output=True).stdout
                with open(f"{d}/{f}", "wb") as out:
                    out.write(data)
            try:
                return sqlite3.connect(f"{d}/{file}").execute(query).fetchall()
            except sqlite3.Error:
                time.sleep(1)
    return []


def change(sql, file="ski.db"):
    """Changes the app's database and returns what the last query finds."""
    done = subprocess.run(["adb", "shell", "sqlite3", f"/data/data/{APP}/files/{file}"], input=sql.encode(),
                          capture_output=True, timeout=120)
    return (done.stdout + done.stderr).decode()


def move_clock(minutes):
    """Sets the clock of the phone forward."""
    adb("shell", "settings", "put", "global", "auto_time", "0")
    now = int(adb("shell", "date", "+%s"))
    adb("shell", "cmd", "alarm", "set-time", str((now + minutes * 60) * 1000))


def wait_for_network():
    end = time.time() + 60
    while time.time() < end:
        if "1 received" in adb("shell", "ping", "-c1", "-W1", "10.0.2.2"):
            return time.time()
    failed.append("the emulator's network did not come back")
    return time.time()


def become_root():
    """Lets the app's own files be read. The connection may break just after booting."""
    for _ in range(10):
        adb("root")
        time.sleep(3)
        if adb("shell", "id", "-u").strip() == "0":
            break


def keep_log():
    """Writes down the phone's whole log from now on: the phone forgets the beginning of a long check.
    To be called after [become_root], which breaks the connection."""
    global log, android
    android = adb("shell", "pidof", "system_server")
    with open(f"{OUT}/log.txt", "wb") as f:
        log = subprocess.Popen(["adb", "logcat", "-b", "all"], stdout=f, stderr=subprocess.DEVNULL)


def explain_failure():
    """Keeps the log only of a run that failed, with what each thread waited for where something hung,
    and tells if it was Android. To be called in a finally: it also counts what is being raised."""
    log.kill()
    if not failed and not sys.exc_info()[0]:
        os.remove(f"{OUT}/log.txt")
        return
    adb("pull", "/data/anr", f"{OUT}/anr")
    location = adb("shell", "dumpsys", "-t", "30", "location")
    with open(f"{OUT}/location.txt", "w") as f:
        f.write(location)
    if not android or adb("get-state").strip() != "device":
        failed.append("the connection to the emulator broke")
        print("\n::error::the connection to the emulator broke, which says nothing about the app.", flush=True)
        return
    if adb("shell", "pidof", "system_server") != android:
        hung = "ANDROID HUNG: it restarted itself during the check"
    elif "DUMP TIMEOUT" in location:
        hung = "ANDROID HUNG: its location service does not answer"
    else:
        return
    failed.append(hung)
    # GitHub shows this on the page of the run.
    print(f"\n::error::{hung}. Read log.txt and anr before blaming the app.", flush=True)


def name_a_freeze():
    """Says at the end of a check that failed if Android had restarted itself, for the checks that keep
    only logcat.txt."""
    if not failed or not os.path.exists(f"{OUT}/logcat.txt"):
        return
    with open(f"{OUT}/logcat.txt", errors="replace") as f:
        if "WATCHDOG KILLING SYSTEM PROCESS" in f.read():
            print("\n::error::ANDROID HUNG: it restarted itself during the check. "
                  "Read logcat.txt before blaming the app.", flush=True)


atexit.register(name_a_freeze)


def notice(id, tag=None):
    """Title, text and channel of a notice on the phone. The tag tells apart who it is about."""
    dump = adb("shell", "dumpsys", "notification", "--noredact")
    record = re.search(rf"NotificationRecord\([^\n]*pkg={APP}[^\n]*id={id} tag={tag or 'null'} "
                       r".*?(?=\n    NotificationRecord|\n  \n|\Z)", dump, re.S)
    if not record:
        return None
    return tuple((re.search(p, record[0]) or ["", ""])[1] for p in (
        r"android\.title=\S+ \((.*?)\)\n", r"android\.text=\S+ \((.*?)\)\n", r"channel=(\w+)"))


def shown(id, tag=None):
    """How often the notice was put up since the start."""
    return len(re.findall(rf"notification_enqueue.*{APP},{id},{tag or 'NULL'},", adb("logcat", "-d", "-b", "events")))


def told(id, what, begin, title, most, tag=None):
    """Waits for a notice and checks that it came within [most] seconds."""
    while time.time() < begin + 100:
        now = notice(id, tag)
        if now and re.search(title, now[0]):
            break
        time.sleep(0.5)
    seconds = time.time() - begin
    check(what, bool(now) and bool(re.search(title, now[0])) and seconds <= most, f"after {seconds:.0f} s: {now}")
    return seconds


def wake_up():
    adb("shell", "input", "keyevent", "KEYCODE_WAKEUP")
    adb("shell", "wm", "dismiss-keyguard")
    time.sleep(3)


def screen_off():
    adb("shell", "input", "keyevent", "KEYCODE_HOME")
    adb("shell", "input", "keyevent", "KEYCODE_SLEEP")
    time.sleep(20)


def tap_notice(pattern, name, grouped=False):
    wake_up()
    adb("shell", "input", "keyevent", "KEYCODE_HOME")
    for _ in range(3):  # going home may close it again
        time.sleep(3)
        adb("shell", "cmd", "statusbar", "expand-notifications")
        if find(pattern, 5):
            break
    # From Android 16 on several notices of an app are one, which only opens the app.
    if grouped and tap("^Expand$", 5, needed=False):
        time.sleep(2)
    shoot(f"30-notice-{name}")
    tap(pattern)
    time.sleep(4)
    shoot(f"31-after-tapping-{name}")
