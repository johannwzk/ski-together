<img src="assets/icon.svg" width="72" height="72" alt="">

# Ski Together

A ski tracker without ads, accounts or paywalls. It records your day and, if you want,
shows your group where everyone is, when they will reach the top and where to meet.

> Early development, first used on real slopes in December 2026.

- **Together:** live positions of your group on a piste map, arrival estimates, meeting suggestions.
- **My day:** speed, distance, vertical, slope steepness, runs, lifts and breaks.
- **History:** every day stays on your phone. GPX import and export.
- **Your server, or none:** tracking works fully offline. Groups run on a small server
  anyone can host.

## Layout

| Folder | What |
|---|---|
| `app/` | The app (Flutter, Android first) |
| `server/` | The group server (Dart) |
| `packages/core/` | Shared logic: tracks, detection, ski maps, routing, protocol |
| `tool/` | Map-data preparation and helpers |
| `docs/` | [Architecture](docs/ARCHITECTURE.md), [protocol](docs/PROTOCOL.md) |

## Licence and data

Code: [MPL-2.0](LICENSE). Pistes and lifts: © OpenStreetMap contributors and
[OpenSkiMap](https://openskimap.org), under the ODbL. Base map: OpenFreeMap / OpenMapTiles.
