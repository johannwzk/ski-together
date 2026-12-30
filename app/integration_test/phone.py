"""An emulator, used through what a person sees: words on the screen and taps."""
import os, re, subprocess, time
import xml.etree.ElementTree as ET


def adb(*args, check=False):
    done = subprocess.run(["adb", *args], capture_output=True, timeout=120)
    if check and done.returncode:
        raise RuntimeError(done.stderr.decode())
    return done.stdout.decode(errors="replace")


def shell(command):
    """Runs a line in the phone's own shell; quote for that one."""
    return adb("shell", command)


def words(node):
    return " ".join(filter(None, (node.get("text"), node.get("content-desc"), node.get("hint")))).strip()


def box(node):
    return tuple(map(int, re.findall(r"\d+", node.get("bounds"))))


class Phone:
    def __init__(self, pictures):
        self.pictures = pictures
        self.failed = []
        self.taps = []
        self.count = 0
        os.makedirs(pictures, exist_ok=True)

    def shoot(self, name):
        self.count += 1
        with open(f"{self.pictures}/{self.count:02}-{name}.png", "wb") as f:
            f.write(subprocess.run(["adb", "exec-out", "screencap", "-p"], capture_output=True).stdout)
        print(f"picture {self.count:02}-{name}", flush=True)

    def nodes(self):
        shell("rm -f /sdcard/ui.xml; uiautomator dump /sdcard/ui.xml")
        try:
            seen = list(ET.fromstring(adb("exec-out", "cat", "/sdcard/ui.xml")).iter("node"))
        except ET.ParseError:
            return []
        # The emulator's own programs sometimes hang and their message covers everything.
        hung = [words(n) for n in seen if "isn't responding" in words(n)]
        if hung:
            print(hung, flush=True)
            ours = "Ski Together" in hung[0]
            if ours:
                self.failed.append("the app hung")
            for n in seen:
                if words(n) == ("Close app" if "Launcher" in hung[0] else "Wait"):
                    self.touch(n)
            return []
        # Google's own message, now and then, when location is switched off.
        if any(words(n) == "No location access" for n in seen):
            print("closed: No location access", flush=True)
            for n in seen:
                if words(n) == "Close":
                    self.touch(n)
            return []
        return seen

    def screen(self):
        return [words(n) for n in self.nodes() if words(n)]

    def touch(self, node):
        x1, y1, x2, y2 = box(node)
        shell(f"input tap {(x1 + x2) // 2} {(y1 + y2) // 2}")
        time.sleep(1.5)

    def find(self, pattern, seconds=25):
        """A button before a headline with the same words, and the innermost one: buttons lie
        inside panels that repeat their text."""
        end = time.time() + seconds
        while True:
            seen = self.nodes()
            hits = [n for n in seen if re.search(pattern, words(n)) and box(n)[2] > box(n)[0]]
            if hits:
                hits = [n for n in hits if n.get("clickable") == "true"] or hits
                return min(hits, key=lambda n: (box(n)[2] - box(n)[0]) * (box(n)[3] - box(n)[1]))
            if time.time() > end:
                print(f"no {pattern!r} on screen:", [words(n) for n in seen if words(n)], flush=True)
                return None

    def expect(self, pattern, what, seconds=25):
        if self.find(pattern, seconds) is None:
            self.failed.append(what)
            return False
        return True

    def expect_not(self, pattern, what):
        if self.find(pattern, 0) is not None:
            self.failed.append(what)

    def tap(self, pattern, seconds=25, needed=True):
        node = self.find(pattern, seconds)
        if node is not None:
            self.taps.append(words(node))
            self.touch(node)
        elif needed:
            self.failed.append(f"nothing to tap: {pattern}")
            self.shoot("missing")
        return node is not None

    def tap_field(self, name):
        """The only field on the screen. Android 14 does not tell its hint."""
        end = time.time() + 25
        while time.time() < end:
            for node in self.nodes():
                if node.get("class") == "android.widget.EditText":
                    self.taps.append(name)
                    return self.touch(node)
        self.failed.append(f"no field: {name}")
        self.shoot("missing")

    def back(self):
        shell("input keyevent KEYCODE_BACK")
        time.sleep(1.5)

    def front(self):
        """The app a person looks at."""
        seen = shell("dumpsys activity activities")
        # Android 12 only has the second one.
        found = (re.search(r"topResumedActivity=.*? ([\w.]+)/", seen)
                 or re.search(r"ResumedActivity: .*? ([\w.]+)/", seen))
        return found[1] if found else ""

    def home(self):
        """Leaves the app. On a slow phone the key would otherwise also close what is opened next."""
        app = self.front()
        shell("input keyevent KEYCODE_HOME")
        for _ in range(20):
            if self.front() not in ("", app):
                break
            time.sleep(1)
        time.sleep(1)

    def open_link(self, link):
        """As a tap on a link in a chat: Android decides which app opens it."""
        print(shell(f"am start -a android.intent.action.VIEW -c android.intent.category.BROWSABLE -d '{link}'"), flush=True)
        time.sleep(4)

    def get_ready(self):
        """Android's own questions before the first recording; they differ between versions."""
        for _ in range(16):
            seen = " | ".join(self.screen())
            if re.search("Pause", seen):
                return
            self.shoot("getting-ready")
            if re.search("Location permission", seen):
                self.tap("(?i)allow all the time", 2, needed=False)
                self.back()
            elif not any(self.tap(p, 0, needed=False) for p in ("(?i)^while using the app$", "(?i)^allow$", "^Continue$", "^Start$")):
                time.sleep(2)
        self.expect("Pause", "not recording")
