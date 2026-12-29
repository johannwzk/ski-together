# The app on an iPhone without the App Store

A plan, not built yet. For a free trial in March 2027 the whole app runs as a web app: the group
server delivers it, Safari puts it on the Home Screen. A web app gets no position once the screen
is off, so the free app [Overland](https://github.com/aaronpk/Overland-iOS) records and sends it.
The app of its own in [IOS.md](IOS.md) stays the better way, but needs a paid Apple membership.

## What changes in the app

The screens talk only to `lib/app_api.dart`; `lib/bootstrap.dart` puts the real services behind it.
The web gets its own bootstrap, chosen by conditional import. Android keeps its services as they are.
`packages/core` needs no change: the page for following friends already runs it in browsers.

| Does not run in a browser | Where | Instead |
|---|---|---|
| SQLite through FFI | `data/database.dart` | The same package's WebAssembly build, stored in IndexedDB. `AppDb` moves to the interface both share (`sqlite3/common.dart`); WAL and the second connection go |
| Isolates | `data/analysis.dart`, `data/gpx_import.dart`, `data/session_store.dart`, `map/map_repository.dart` | The same functions called directly, a web worker if a long day stutters |
| Files, `path_provider` | `map/map_repository.dart`, `data/session_store.dart`, `data/gpx_import.dart` | Map cells in the browser's database; GPX and backup as bytes to the share sheet or a download |
| Recording service, `flutter_foreground_task` | `recording/recorder_service.dart`, `recorder_host.dart`, `recorder_client.dart` | A `RecorderController` that fetches points from the server and feeds `LiveSegmenter` |
| Barometer, battery | `recording/recorder_service.dart` | Air pressure from Overland, where the iPhone has it |
| Permissions, `Platform` | `recording/permissions.dart`, `group/copied_invite.dart` | A page that explains how to set up Overland |
| `HttpClient`, WebSocket with a header | `group/group_api.dart`, `group/group_client.dart` | The browser's own client; asking every five seconds, as the page for following does |
| Small map server, kept map areas | `map/offline_map.dart`, `map/region_store.dart` | Nothing: the background map needs a network |

The other plugins name web support: MapLibre, share sheet, file picker, QR scanner, links, settings,
staying awake. None of them has been tried here in Safari, and the map screen needs the closest look.

## How a position travels

1. In the web app the person joins and chooses "record with Overland". The server makes a **key that
   can only deliver points**. A link `overland://setup?url=…&token=…` enters address and key in
   Overland; a second one, `overland://profile?…`, chooses best accuracy and a short distance.
2. Overland sends batches to `POST /api/overland`: GeoJSON with time, place, height, speed and
   accuracy, in whole seconds and whole metres of height. Without a network it keeps them and sends
   later. It deletes a batch once the answer is `{"result": "ok"}`.
3. The server makes the newest point the member's live position, under today's rules: in memory only,
   gone after six hours, none while hidden. Old batches never move somebody back.
4. The server writes the points to a file for this member. The web app fetches them when it opens
   and every few seconds while it is on the screen, stores them, and **then confirms; that deletes
   them on the server**.
5. The web app finds lifts and runs with the code Android uses. It also sends what the server cannot
   know, such as the lift somebody is on; friends see this only while it is open.

### What the server keeps

- Raw points only for members who chose this way, and only until their web app has confirmed them.
- **At most 48 hours** after arrival, then they are deleted unseen. That covers an evening and a day
  without opening the app, but not a week. The app says so, and warns before it happens.
- They must be on disk: Overland has deleted them, so a restart would lose a day otherwise. They stay
  out of backups and logs, with a limit per member.
- Nobody else gets them. No call returns another member's points; friends get the live position only.
- They may outlive the group by those 48 hours. Otherwise the last day is lost when the group ends in
  the evening. So the key to fetch them does not depend on the group.
- To unknown or old keys the server answers "ok" and stores nothing. Otherwise Overland would keep
  piling up points and report errors after the holiday. The setup page shows whether points arrive.

`server/README.md`, `PROTOCOL.md` and principle 3 in [ARCHITECTURE.md](ARCHITECTURE.md) promise today
that the server never receives tracks. They have to name this exception before the first person uses it.

### What the browser keeps

Days, settings and learned lift times stay in the browser. iOS may clear that storage when space runs
out, and removing the web app may delete it. The app asks for lasting storage, and offers a
**backup file** with everything after each day, and a way to read it back in.

## What does not work this way

- No notices, no news about friends in the pocket, no automatic end of a day: a closed web app does
  nothing. Lifts and runs appear when it is opened, after a moment of fetching.
- Without a network the day goes on in Overland, but the web app sees no new points of its own.
  Whether the app itself opens offline depends on a service worker that we have to write.
- Starting and stopping happens in Overland. A forgotten stop costs battery and sends the way home.
- Background map only with a network. Lifts and pistes stay on the phone.
- An invite link opens Safari, and the Home Screen app does not see what Safari stored. So people join
  **inside** the installed app, by pasting the invite or scanning it.
- Updates arrive by themselves, but the first start loads several megabytes.

Not known until somebody tries it on a real iPhone: battery use and gaps with Overland in a pocket all
day, how often it sends, how fluent the Flutter screens and the map are, and how long iOS keeps the data.

## Order of work

**First step, which proves the idea** (no app work, about 100 lines): on a test server, a
`POST /api/overland` that shows the newest point as a member's live position and stores nothing. One
person with an iPhone carries Overland for an hour, screen off, while others watch on the existing map.
In March there may be no time left for surprises, so borrow an iPhone by the end of January. If the
points come with long gaps or the battery suffers, stop here.

1. Server: store points, fetch, confirm, delete after 48 hours. Tests for who may read what.
2. `flutter build web` with the demo day on a real iPhone: are screens and map fluent? If not, extend
   the existing page for following instead of moving the whole app.
3. Database and map cells in the browser; import a GPX day, reload, and find it again.
4. The recorder that fetches points; its result must equal the same day imported from GPX.
5. Joining, setting up Overland, hiding, leaving; texts in five languages.
6. Backup file, there and back. Service worker, icon, the server delivers the app.
7. A whole day with an iPhone before Davos.

*Sources, December 2026: our code; the README and source of Overland 1.4 (iOS 15 or newer), whose own
website did not answer; WebKit's notes on storage. No step was tried out.*
