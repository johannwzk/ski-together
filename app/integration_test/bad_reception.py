#!/usr/bin/env python3
"""Checks on an emulator what happens on a mountain with bad reception: none at
all, a server that does not answer, and a network that is slow and loses a lot.

Usage: bad_reception.py <apk> <server binary> <folder for pictures>
"""
import asyncio, json, random, re, sqlite3, subprocess, sys, tempfile, threading, time

from phone import *

PROXY = "http://10.0.2.2:8771"  # the server as the phone sees it, through Network
BACK_WITHIN = 30


class Network(threading.Thread):
    """Lies between phone and server, counts the requests and spoils the connection."""

    daemon = True
    mode = "good"

    def __init__(self):
        super().__init__()
        self.requests = []  # (time, method and path)

    def run(self):
        asyncio.run(self.serve())

    async def serve(self):
        async with await asyncio.start_server(self.connected, "0.0.0.0", 8771) as s:
            await s.serve_forever()

    async def connected(self, phone_in, phone_out):
        lost = [self.mode == "slow" and random.random() < 0.2]
        server_in, server_out = await asyncio.open_connection("127.0.0.1", 8770)
        await asyncio.gather(self.pipe(phone_in, server_out, lost, True), self.pipe(server_in, phone_out, lost, False))

    async def pipe(self, source, target, lost, count):
        try:
            while data := await source.read(4096):
                if count and (m := re.match(rb"(GET|POST|PATCH|PUT|DELETE) \S+", data)):
                    self.requests.append((time.time(), m[0].decode()))
                if self.mode == "silent":
                    lost[0] = True  # and stays so, like a connection after a tunnel
                if self.mode == "slow":
                    await asyncio.sleep(random.uniform(0.5, 1.5) + len(data) / 4000)
                if not lost[0]:
                    target.write(data)
                    await target.drain()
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


def stored(query):
    """One value from the app's database."""
    row = rows("ski.db", query)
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


def points():
    return stored("SELECT count(*) FROM points") or 0


def records(what, seconds):
    before = points()
    time.sleep(seconds)
    new = points() - before
    check(f"records {what}", new >= seconds * 0.5, f"{new} points in {seconds} s")


def position_time():
    """When the others last heard where the phone is."""
    members = api("GET", "/api/group", token=token)["members"]
    return next(((m.get("position") or {}).get("time", 0) / 1000 for m in members if m["name"] == "Alex"), 0)


def comes_back(after, begin):
    """Waits until the others see the phone and the phone sees the others."""
    own = friends = None
    while time.time() < begin + 90 and not (own and friends):
        if not own and position_time() > begin:
            own = time.time() - begin
        if not friends and any("/api/ws" in r for r in network.since(begin)):
            friends = time.time() - begin
        time.sleep(0.5)
    for who, seconds in (("the others see me", own), ("I see the others", friends)):
        check(f"{who} again {after}", bool(seconds) and seconds <= BACK_WITHIN, f"after {seconds or 99:.0f} s")
    time.sleep(max(0, begin + 60 - time.time()))
    calm(f"in the minute {after}", begin, 25)
    # In words of the screen, not only of the network.
    seen = " ".join(map(words, nodes()))
    check(f"the screen says so {after}", "Lena" in seen and "No connection" not in seen)


def keep_map(name):
    """Takes the offer to keep the background map, and waits for the download."""
    check(f"offers to keep the map of {name}", bool(find(f"Save map of {name}", 90)))
    shoot(f"10-offer-{name}")
    print([words(n) for n in nodes() if "Works offline" in words(n)])
    tap("^Save$")
    shoot(f"11-saving-{name}")
    begin = time.time()
    while time.time() < begin + 300:
        state = json.loads(stored("SELECT v FROM kv WHERE k = 'offlineMap'") or "{}")
        if state.get("kept") or not state.get("loading"):
            break
        time.sleep(3)
    kept = state.get("kept")
    check(f"keeps the map of {name}", bool(kept) and name in kept["area"]["name"],
          f"{kept and kept['area']} after {time.time() - begin:.0f} s")
    for what, query in (
        ("tiles", "SELECT z, count(*), sum(length(data)) FROM tiles t JOIN region_tiles r ON r.tile_id = t.id GROUP BY z"),
        ("the rest", "SELECT kind, count(*), sum(length(data)) FROM resources s JOIN region_resources r ON r.resource_id = s.id GROUP BY kind"),
    ):
        print(f"{what} (which, how many, bytes):", rows("mbgl-offline.db", query), flush=True)


def calm(when, begin, most):
    seen = network.since(begin)
    kinds = {r: seen.count(r) for r in sorted(set(seen))}
    check(f"few requests {when}", len(seen) <= most, f"{len(seen)}: {kinds}")


def wait_for_network():
    end = time.time() + 60
    while time.time() < end:
        if "1 received" in adb("shell", "ping", "-c1", "-W1", "10.0.2.2"):
            return time.time()
    failed.append("the emulator's network did not come back")
    return time.time()


network = Network()
network.start()
server, token, code = open_group(PROXY)
try:
    for _ in range(10):  # just after booting the connection may break
        adb("root")
        time.sleep(3)
        if adb("shell", "id", "-u").strip() == "0":
            break
    install()
    Skier().start()
    open_app()
    find("With friends", 60)
    join(PROXY, code)
    start_recording()
    records("with good reception", 20)
    keep_map("See")
    shoot("20-online")

    print("\n== no reception", flush=True)
    flight_mode(True)
    time.sleep(5)
    adb("shell", "am", "force-stop", APP)
    open_app()
    check("starts without reception", bool(find("Pause|Start", 60)))
    check("friends stay visible", bool(find("Lena", 10)))
    check("says that there is no connection", bool(find("No connection", 20)))
    shoot("21-offline-cold-start")
    records("without reception", 30)
    # A part of the map not looked at before.
    adb("shell", "input", "swipe", "900", "700", "200", "700", "300")
    time.sleep(4)
    shoot("22-offline-moved")
    tap("Lena", needed=False)
    time.sleep(3)
    shoot("23-offline-friend")
    flight_mode(False)
    comes_back("after no reception", wait_for_network())
    shoot("24-back")

    print("\n== a server that does not answer", flush=True)
    network.mode = "silent"
    begin = time.time()
    time.sleep(100)
    calm("while nobody answers", begin, 30)
    shoot("25-no-answer")
    network.mode = "good"
    comes_back("after no answers", time.time())

    print("\n== slow and losing a lot", flush=True)
    network.mode = "slow"
    # The same for everything from the internet, as far as the machine allows it.
    subprocess.run("sudo tc qdisc add dev eth0 root netem delay 600ms 200ms loss 15%", shell=True)
    begin, ages = time.time(), []
    before = points()
    while time.time() < begin + 120:
        time.sleep(5)
        ages.append(time.time() - position_time())
    check("records on a slow network", points() - before >= 60, f"{points() - before} points in 120 s")
    ages.sort()
    check("the others mostly know where I am", ages[len(ages) // 2] <= 30, f"typically {ages[len(ages) // 2]:.0f} s old, at worst {ages[-1]:.0f} s")
    calm("on a slow network", begin, 45)
    shoot("26-slow")
    subprocess.run("sudo tc qdisc del dev eth0 root", shell=True)
    network.mode = "good"
    comes_back("after a slow network", time.time())
    shoot("27-end")

    print("\n== another ski area", flush=True)
    # One of the largest there are, so what a download may weigh is checked too.
    Skier.bottom, Skier.top = (45.3967, 6.5656, 1450), (45.4148, 6.6010, 2400)
    keep_map("Les Trois Vall")

    check("no crash", f"Process: {APP}" not in adb("logcat", "-d", "-b", "crash"))
finally:
    with open(f"{OUT}/logcat.txt", "w") as f:
        f.write(adb("logcat", "-d"))
    server.kill()
print("\nFAILED: " + "; ".join(failed) if failed else "\nAll steps worked")
sys.exit(bool(failed))
