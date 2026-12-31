#!/usr/bin/env python3
"""The language of the app in Android's own settings (since Android 13) and in those of the
app: whatever is chosen in one place counts in the other too, and after closing the app.

Usage: app_language.py <apk> <server binary, not used> <folder for pictures>
"""
import re, sys

from days import *

APK, _, OUT = sys.argv[1:4]
phone = SkiPhone(OUT)
# How the app itself says "History" and "Settings".
HISTORY = {"en": "History", "de": "Verlauf", "fr": "Historique", "it": "Cronologia"}
SETTINGS = {"en": "Settings", "de": "Einstellungen", "fr": "Réglages", "it": "Impostazioni"}
NAMES = {"de": "Deutsch", "en": "English", "fr": "Français", "it": "Italiano", "nl": "Nederlands"}


def in_android():
    """What Android keeps for the app: a language, or nothing for "as on the phone"."""
    said = shell(f"cmd locale get-app-locales {APP} --user 0")
    print(said.strip(), flush=True)
    return re.search(r"\[(.*?)\]", said)[1].split("-")[0]


def android_says(what, language):
    for _ in range(10):
        if in_android() == language:
            break
        time.sleep(1)
    phone.check(f"{what}: Android has {language or 'no language of its own'!r}", in_android() == language)


def app_speaks(what, language):
    ok = phone.expect(f"^{HISTORY[language]}", f"{what}: the app does not speak {language}", 40)
    print("ok  " if ok else "BAD ", what, flush=True)
    phone.shoot(f"app-{language}")


def choose_in_android(language, country):
    """On the page of Android's settings that lists the languages of this app."""
    phone.home()
    shell(f"am start -W -a android.settings.APP_LOCALE_SETTINGS -d package:{APP}")
    time.sleep(3)
    phone.shoot("android-settings")
    # The phone's own language stands first and is not repeated below.
    seen = " | ".join(phone.screen())
    print("Android offers:", seen, flush=True)
    for name in NAMES.values():
        phone.check(f"Android offers {name}", name in seen)
    phone.tap(f"^{NAMES[language]}")
    # A second page asks for the country, and only that chooses the language.
    time.sleep(2)
    phone.shoot("android-countries")
    phone.tap(country)
    time.sleep(2)
    phone.home()
    phone.open_app()


def choose_in_app(now, name):
    phone.tap(f"^{HISTORY[now]}")
    phone.tap(f"^{SETTINGS[now]}$")
    tile = {"de": "Sprache", "fr": "Langue"}[now]
    phone.scroll_to(f"^{tile}")
    phone.tap(f"^{tile}")
    phone.shoot("languages-in-the-app")
    phone.tap(f"^{name}")
    time.sleep(2)
    phone.back()


phone.wait_until_ready()
adb("install", "-r", APK, check=True)
try:
    phone.just_me()
    app_speaks("as on the phone", "en")
    android_says("nothing chosen yet", "")

    choose_in_android("de", "^(Deutschland|Germany)")
    app_speaks("chosen in Android's settings", "de")

    choose_in_app("de", NAMES["fr"])
    app_speaks("chosen in the app", "fr")
    android_says("chosen in the app", "fr")

    choose_in_app("fr", "Comme sur le téléphone")
    app_speaks("as on the phone again", "en")
    android_says("as on the phone again", "")

    shell(f"am force-stop {APP}")
    shell(f"cmd locale set-app-locales {APP} --user 0 --locales it")
    phone.open_app()
    app_speaks("chosen while the app was closed", "it")
    shell(f"am force-stop {APP}")
    phone.open_app()
    app_speaks("after closing the app", "it")
    android_says("after closing the app", "it")
finally:
    failed = phone.finish()
sys.exit(failed)
