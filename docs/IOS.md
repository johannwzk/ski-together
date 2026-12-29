# The app on iPhones

The branch `ios` holds a native iPhone app that builds and runs in a simulator. **It was never on a
real iPhone, and nobody can install it yet**: that needs a paid Apple membership, which we don't have
for now. Until then iPhones use the page for following friends; the plan for March is
[WEB-APP.md](WEB-APP.md).

## What works

Seen on 29 December 2026 in a simulator (iPhone 17, iOS 26.5, workflow **iOS**): opening an
invite, joining, iOS's questions for location and notices, recording, the map with friends, a friend's
page, My day, recording for a minute behind the home screen, dark mode, opening the app again after it
was ended, ending the day and finding it in History. The friends' server had the position. A simulator
has no height and no barometer, so lifts, descent and steepness stayed empty.

## Known fault

**After iOS ended the app, recording goes on only once somebody opens it.** In two simulator runs iOS did
start the app again by itself, about 50 seconds after its end, but nothing was recorded until the tour
opened it two minutes later. The logs point to this: iOS prepares the screens in the background too. So
`Resume.swift` finds a scene and leaves the work to the app, and `RecorderClient` waits until it is
visible. To try first: in `Resume.swift`, ask for `applicationState == .background` instead of
`connectedScenes.isEmpty`.

The tour prints "started the ended app again: false" even so, because it does not notice starts that are
not its own; the times in `app.log` tell.

## How it is made

The screens and the recorder are the same Dart code as on Android. Only what the system gives is Swift,
in `app/ios/Runner/`:

| File | Job |
|---|---|
| `GpsChannel.swift` | GPS with height and accuracy, going on with the screen off |
| `RecorderEngine.swift`, `Resume.swift` | Start the recorder without a screen when iOS starts the ended app again |
| `Notices.swift` | Notices from the recorder |
| `*.lproj/InfoPlist.strings` | iOS's own questions in five languages |

iOS 15.5 is the oldest version the map allows. There is no Podfile; packages come through Swift
Package Manager.

## Different from Android

- The recorder lives in the app, not in a service of its own. **Swiping the app away ends the
  recording**; a notice is meant to say so. Going on by itself needs the location
  permission "Always" and some hundred metres of movement, and has the fault above.
- iOS shows its location sign instead of our notification, also during a pause.
- No battery settings and no download of new versions inside the app.
- An invite `https://…` link still opens the page for following. The app takes an invite by QR code,
  as pasted text, or as a `skitogether://…` link, which the page shows only on Android.

## Missing

- Links `https://…/j/…` that open the app directly. The server is ready (`SKI_APPLE_TEAM`); the app
  still needs an entitlement for its domain, which needs the membership too.
- The notice about an interrupted recording is in English only.
- Signing, a version for TestFlight, privacy manifests for the plugins that bring none
  (`flutter_foreground_task`, `maplibre_gl`).

## Never tried on a real iPhone

GPS in a pocket for a whole day, battery use, barometer and the motion permission, notices on a locked
phone, the camera for QR codes, whether iOS starts the app again after a crash or after swiping it away,
speed of the map.

## Building and testing

There is no Mac; GitHub's runner does both, in the workflow **iOS**. GitHub offers its button only for
workflows on `main`; until then, add `push: { branches: [ios-try] }` to `ios.yml` and push that to a
branch `ios-try`. It builds without signing, then `app/integration_test/ios/tour.py` uses
the app in a simulator like a person would: a real server, two friends, a made-up route. The pictures
are in the artifact `ios`.

## TestFlight, not in use

Nothing is set up or uploaded. If the group wants the native app later:

- Apple Developer Program, 99 USD a year, in the name of one person.
- Up to 100 testers who belong to the team, or up to 10,000 by link. The first version for outsiders is
  reviewed by Apple. Each build runs 90 days.
- No Mac needed: build without signing on the runner, then `xcodebuild -exportArchive` signs in the
  cloud and uploads, with an App Store Connect key stored as a GitHub secret. Read about, not tried.
