# Architecture

## Principles

1. **Recording never loses data.** Every fix is on disk within seconds; a crash, a killed
   app or an empty battery costs at most the last few seconds.
2. **Recording needs no network.** Mountains have bad reception. Lifts and pistes stay on the
   phone too; the background map does only where it was looked at lately, or kept with a tap.
   Without a network friends are shown where they were last.
3. **The server knows as little as possible.** It relays newest positions and forgets them.
   Detection, estimates and meeting suggestions run on the phones.
4. **Powder counts.** Runs are detected from movement. Pistes only add names and routes.
5. **Nothing is filtered away** without the person asking for it (car rides, flights).

## Parts

`packages/core` (pure Dart)

| File | Job |
|---|---|
| `models.dart`, `ski_map.dart`, `protocol.dart`, `geo.dart` | Shared types. The contract between all parts |
| `gpx.dart` | Read and write GPX 1.0/1.1 |
| `segmentation.dart` | Points to lifts, runs, breaks; whole track and live, same result |
| `stats.dart` | Totals, max speed without GPS spikes, chart series, fastest stretches |
| `steepness.dart` | Slope angle live, per run, per piste |
| `matching.dart` | Which lift or piste a point or segment belongs to |
| `map_data.dart` | Compact map tile format, grid of cells |
| `lift_times.dart` | Ride-time estimates: learned, from map data, or by lift type and length |
| `forecast.dart` | Where a friend probably is now, and when they reach the end of the lift or slope |
| `router.dart` | Network of lifts and pistes; fastest way and arrival times |
| `meet.dart` | Meeting suggestions |

`app`

| Folder | Job |
|---|---|
| `lib/data/` | SQLite storage (sessions, points, segments, own lift rides, notes, photos), settings, GPX import/export, backup |
| `lib/recording/` | Foreground-service isolate: GPS and barometer to disk, live detection, sending the position |
| `lib/group/` | Group membership, HTTP client, WebSocket listener for the UI |
| `lib/map/` | Map-data download and cache, MapLibre style and layers; piste maps from the resorts' own websites, as tiles |
| `lib/ui/` | Theme, three tabs, sheets, screens; `pistemap/` draws on a resort's picture instead of the map |

`server`: one Dart program behind a reverse proxy. Groups in a JSON snapshot, positions only in memory.
`server/web`: the page for following in the browser, Dart compiled to JavaScript and packed into the server.

`tool/map_data`: turns OpenSkiMap's worldwide files, and huts from OpenStreetMap, into small cell files, run weekly by
GitHub Actions and served from GitHub Pages. Phones only download the cells around them.

`tool/piste_maps`: finds lifts and pistes on a resort's painted panorama, for the piste map mode. It is run by hand
for each new picture. Its results are published with the map data; the pictures never are. A phone loads those from the
resort itself, when somebody asks for it. Turning its PDF into tiles needs much memory, so that happens in an Android
process of its own: if Android ends it, the app and the recording go on.

`app/assets/patrol.json`: phone numbers of ski patrols, each from a page of its ski area, see
[ski-patrol.md](ski-patrol.md). It comes with the app and is published with the map data too, so that a number can be
corrected without a new app.

## Two isolates on the phone

- **Recorder isolate** (inside the Android foreground service). Survives the UI being closed.
  Owns GPS, barometer, writes points, runs the live detector, POSTs the newest position
  when a group is active and not paused.
- **UI isolate.** Reads the database, receives snapshots from the recorder, holds the
  WebSocket for friends only while the app is on screen.

Both open the same SQLite files in WAL mode. The recorder is the only writer of the active session.

## Days, edits and backups

- **Nothing recorded is destroyed by an edit.** Cutting marks points as `hidden`. Splitting and
  joining write new sessions and leave the old ones as `replaced`, which is what undo brings back.
- **A backup** is a zip with a copy of the database: finished days with notes and photos, settings,
  routes and places of one's own, never the group. Restoring goes through the GPX import, so days that are already there
  are recognised and none is lost.
- **Two files.** `ski.db` holds the days, `ski-phone.db` what belongs to this phone and its owner:
  the group with its key, invites, the name. `AppDb.getJson` and `putJson` find the right one. A key goes
  to `ski-phone.db` unless `_goesWithDays` in `database_apart.dart` lists it, so a new one is private
  until somebody decides otherwise.
- **Android's own backup** takes only what `res/xml/data_extraction_rules.xml` names, never
  `ski-phone.db`. Google saves nothing at all of an app with more than 25 MB, so it gets the folder
  `saved/` instead of the database: each finished day packed into a small file (about 170 KB for seven
  hours) without photos, the newest first and at most 20 MB, plus settings, routes and own places. `SavedDays` keeps the
  folder up to date and reads it back on a new phone. A transfer from phone to phone has no such
  limit and takes `ski.db` itself, with photos. (`integration_test/android_backup.py` checks both.)
- **Photos** are small copies inside the database, so they follow every edit and every backup.
- **Database changes** are steps at the end of `AppDb._steps`. `test/services/old_schema.dart` holds the
  tables of the first releases; updating from them must keep every day.

## Conventions

- Units inside the code: metres, m/s, degrees, UTC. Conversion happens in the UI only.
- UI language: English, all texts in one place so translations can follow.
- Slope angles are described as piste steepness, never as avalanche information.
