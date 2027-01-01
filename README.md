<img src="assets/icon.svg" width="72" height="72" alt="">

# Ski Together

A ski tracker without ads, accounts or paywalls. It records your day and, if you want,
shows your group where everyone is, when they will reach the top and where to meet.

> Early development, first used on real slopes in December 2026.

- **Together:** live positions of your group on a piste map, arrival estimates, meeting suggestions.
- **My day:** speed, distance, vertical, slope steepness, runs, lifts and breaks.
- **History:** every day stays on your phone. Cut, split or join days, add a note and photos,
  send friends a picture of the day. GPX import and export.
- **Only what you want to see:** hold a finger on a number to hide it. Or switch on the simple mode:
  only your max speed and distance. Everything else is still recorded.
- **Backup:** all days with their photos in one file, kept where you like. Android's own backup brings
  the days to your next phone as well, without photos and without your group.
- **Your server, or none:** tracking works fully offline. Groups run on a small server
  anyone can host.

## Get the app

Download [ski-together.apk](https://github.com/johannwzk/ski-together/releases/latest/download/ski-together.apk)
on an Android phone (8 or newer) and open it. Android asks once whether your browser may
install apps. A newer version installs over the old one; your days stay.

To ski with friends, one of you creates a group and sends the link. The others tap it,
type a name and are in. On an iPhone or a computer the same link shows everybody on a map in the
browser.

Groups use `ski.wieczorek.ai` unless you choose another server.
[Setting up your own](server/README.md) takes two commands.

## Layout

| Folder | What |
|---|---|
| `app/` | The app (Flutter, Android first) |
| `server/` | The group server (Dart) |
| `packages/core/` | Shared logic: tracks, detection, ski maps, routing, protocol |
| `tool/` | Map-data preparation and helpers |
| `docs/` | [Architecture](docs/ARCHITECTURE.md), [protocol](docs/PROTOCOL.md), [translating](docs/TRANSLATING.md) |

## Licence and data

Code: [MPL-2.0](LICENSE). Pistes and lifts: © OpenStreetMap contributors and
[OpenSkiMap](https://openskimap.org), under the ODbL. Base map: OpenFreeMap / OpenMapTiles.
