# Map data

Turns the worldwide files of [OpenSkiData](https://openskidata.org) (the data behind
OpenSkiMap.org) into small static files. The [workflow](../../.github/workflows/map-data.yml)
does this every Monday and publishes them on GitHub Pages:

`https://johannwzk.github.io/ski-together/`

| File | Content |
|---|---|
| `cells/<key>.json` | Lifts, pistes, areas and places (huts, restaurants, toilets) of a 0.1° cell; key from `mapCellKey`. 404 means: nothing there |
| `heights/<key>.bin` | Heights of the ground near the lifts and pistes of a cell, see below. 404 means: not known |
| `areas.json` | All named downhill areas: id, name, centre, country |
| `piste_maps/` | Where lifts and pistes are on the piste maps of some areas, copied from [`tool/piste_maps`](../piste_maps) |
| `patrol.json` | Phone numbers of ski patrols, copied from [`app/assets`](../../app/assets/patrol.json). See [docs/ski-patrol.md](../../docs/ski-patrol.md) |
| `meta.json` | Date, format version, counts, attribution |
| `places.geojsonseq` | The places again, as they came from OpenStreetMap. Next week's build uses it when their source fails |
| `heights.tar` | All height files in one, from which next week's build goes on |

The format is defined by [`map_data.dart`](../../packages/core/lib/src/map_data.dart) in the
core package, which writes and reads it.

## Run it here

```sh
mkdir -p in && cd in
for f in ski_areas lifts runs; do
  curl --compressed -fO "https://tiles.openskimap.org/geojson/$f.geojson"   # about 1 GB
done
cd ..
./fetch_places.sh in   # huts; 2.4 GB, needs osmium-tool; may be left out
dart pub get && dart run bin/build_map.dart in out
```

Takes about half a minute and 450 MB of memory. December 2026: 6,400 cells, 38 MB in total,
largest cell 220 kB (before gzip).

## Heights

How steep a run was cannot be told from the phone: its elevation is off by some 5 m now here, now
there, which over 50 m makes 5 degrees. So the app looks up the ground under the track.

`dart run bin/build_heights.dart out 60` writes them for all cells in `out`, stopping after 60 minutes.
The source is one archive of [Mapterhorn](https://mapterhorn.com), read tile by tile. What is there
already stays, unless a piste or lift has moved out of it; what did not get done follows next week.

- A grid of 15 m in whole metres, up to 300 m beside lifts and pistes, packed with gzip. Format:
  [`heights.dart`](../../packages/core/lib/src/heights.dart) in the core package.
- 20 to 70 kB for a cell of a big area in the Alps.
- Against heights of 1 to 5 m resolution the steepness of seven well-known steep pistes is off by
  1.5 degrees (root mean square). 30 m steps would be off by 2.4.

## What is kept

- Lifts that operate, are not private and do not belong to a purely nordic area. Lifts far from any
  piste (city cable cars) are dropped.
- Runs with the use downhill, skitour, snow park or connection.
- Lines point uphill for lifts and downhill for pistes, checked with the elevations. A lift tagged
  `oneway=yes` keeps the direction it is drawn in, since a few really carry people down.
- Funiculars and railways are cut into pieces in OpenStreetMap; pieces of the same name and number
  that touch are one lift here.
- Touring routes without a difficulty count as `freeride`.
- Ids are OpenStreetMap ids (`w123` way, `r123` relation; `-2`, `-3` when one object became several
  features). OpenSkiData's own ids are content hashes and change with every edit, which would break
  recorded days and learned lift times.
- Staffed huts, restaurants, cafés, bars and toilets of the **Alps and Andorra**, at most 150 m from a
  piste or lift station. Where more than six places to eat are that close together it is a village, and
  only those within 40 m stay. Touring routes count for huts only. Rules in
  [`places.dart`](lib/places.dart). Other regions: add their Geofabrik extract to
  [`fetch_places.sh`](fetch_places.sh).
- No opening hours: few places have them, and often those of the summer.

## Terms of the sources

Checked on 2026-12-29 at [openskidata.org](https://openskidata.org):

- Automated downloads are allowed **at most once per day**. We download once per week, in one place,
  and phones use our files only.
- Direct use of the vector tiles at tiles.openskimap.org is **not** allowed. We do not use them.
- The formats are not stable, so the build fails rather than publish when far too little comes out.
- Licence: ODbL 1.0. Derived databases like ours must stay under the ODbL. To be credited wherever the
  data is shown: OpenSkiData / OpenSkiMap.org, © OpenStreetMap contributors, Skimap.org,
  Who's On First, © Mapterhorn (elevation).

The places come from the OpenStreetMap extracts of [Geofabrik](https://download.geofabrik.de), also
ODbL, one download per week. We do not ask Overpass, whose public servers are meant for small queries
and which itself points to extracts for regular ones.

[Mapterhorn](https://mapterhorn.com/attribution) joins open height models and asks for no key. Those of
the Alps: geoland.at (Austria, CC BY 4.0), Bavaria (CC BY 4.0), swisstopo (Switzerland, open data naming the source), IGN (France, Licence Ouverte
2.0), Aosta Valley, Piedmont, Lombardy and TINITALY (CC BY 4.0), Trentino (CC BY 2.5), South Tyrol (CC0),
Slovenia (CC BY 4.0); elsewhere among others Copernicus GLO-30. After the first build only new cells are
fetched.
