# Piste maps

Finds a resort's lifts and pistes on its painted panorama, so that the app can use the
panorama as a map: positions, friends, the meeting place, taps and routes.

The result is one small file per panorama in [`maps/`](maps). It says where a place on a lift or
piste is on the picture, as "40 % up lift w123 is at x 0.31, y 0.22", and where the resort offers the
picture. The [map data workflow](../../.github/workflows/map-data.yml) publishes the files, and the
app shows its piste map button wherever there is one.

## Rules

- **The picture belongs to the resort or its painter.** Never add a panorama, a part of one or a
  file made from its drawing (PDF, SVG, screenshot) to this repository, an issue, a build or a
  server. A phone loads the file itself from the resort's own public address when somebody asks for
  it, and keeps it to itself.
- **Only what a site offers.** The address must answer an ordinary request. If the site refuses
  (403, 429, robots.txt), has only a viewer, or its terms forbid linking or a private copy, leave the area out.
- **Only our own coordinates.** Sparse marks along lifts and pistes that OpenStreetMap knows; no names,
  numbers or shapes from the picture.
- **Wrong is worse than nothing.** Leave out whatever is doubtful, see below for what has to be right.

## Add an area

Works for PDFs whose lifts and pistes are drawn as lines. It needs `poppler-utils`. Work in a folder
outside the repository.

1. Get the map cells around the area from <https://johannwzk.github.io/ski-together/> (`cells/470_103.json`:
   south-west corner in tenths of a degree) into a folder `cells/`, and the resort's PDF.
2. Take the page apart:
   ```sh
   pdftocairo -svg -f 1 -l 1 map.pdf page.svg
   pdftotext -bbox -f 1 -l 1 map.pdf page.bbox.html
   ```
3. Write a recipe, like [`recipes/ischgl.json`](recipes/ischgl.json). The class `Recipe` in
   [`lib/pair.dart`](lib/pair.dart) explains every entry. This lists the line styles of the page, to
   find out which are lifts and which are pistes of what difficulty:
   ```sh
   dart run bin/pair.dart recipe.json cells page.svg page.bbox.html out.json --styles
   ```
   `source` holds the address, size and SHA-256 of the file, the page it is linked from and the owner.
4. Pair, and read what it says:
   ```sh
   dart run bin/pair.dart recipe.json cells page.svg page.bbox.html out.json
   ```
   Lifts are found by their printed name and by where the others say they should be. Pistes follow the lines
   of their colour. What it gets wrong or leaves out is paired by hand with `hands`, or left out with `skip`.
   A piste is left out by itself when it cannot be right: it shares a drawn line with one that is
   over 100 m away, it does not meet the pistes it meets on the mountain, it runs back over its own line or
   stands still for more than 150 m, or it shrank to a point.
   The app leaves a gap there.
5. Check it. All of these have to be good before a map goes to `maps/`:
   - **Printed numbers.** A tap on a printed piste number must find that piste. Look at every one that finds
     another (`out.json.taps`) and explain it.
   - **Neighbours.** Without looking at the numbers: places next to each other on the mountain are next to each
     other on the picture, and no drawn line belongs to two pistes that are apart. `joins` says how many do not meet.
   - **By eye, one by one.** Put every single piste on the picture beside the same piste on the ground, with
     marks at every tenth, and compare the bends, the crossings and both ends. Draw the stations of the lifts in as well. No number replaces this: the numbers above were
     good while pistes were cut across a loop, sat on the line next to them or on the wrong side of a lift. After
     every change look again at what is new or has moved. If you are not sure, `skip` it.
   - **Left out.** Each lift and piste is hidden in turn and placed by the others alone. Half of them
     should be within about 0.5 % of the width, and none that is shown more than 3 % off.
   - **Blind.** With `--blind` the pairing does not use the piste numbers. They must still fit.
6. Copy the result to `maps/`, the recipe to `recipes/`, and list the new map:
   ```sh
   dart run bin/list.dart cells maps && dart test
   ```

`cells/` must hold every cell that a map reaches into, for all maps in `maps/`.

## When the resort changes its picture

The app compares the SHA-256 of what it has loaded. A file nobody has paired yet is shown without any positions,
and the app says so. Repeat the steps above with the new file; phones find the new pairs by themselves.

## Released

| Area | Season | Lifts | Pistes | Printed numbers | Left out: half / 90 % within |
|---|---|---|---|---|---|
| Ischgl – Samnaun | 2026/27 | 46 of 47 | 196 of 278 | 94 right, 5 beside unpaired ones, 23 without a piste | 0.36 % / 0.91 % of the width |

A map that is ready but not published yet lies in a folder `waiting/` next to `maps/`. The app only learns about the
maps in `maps/`: with an empty list there, nobody sees the button.

To withdraw a map with a fault, take it off the list in `maps/index.json`, but keep the file: phones go on
with the last list they got when there is none. They ask for the list every hour while somebody looks
at the map, and then the button and the picture are gone, also where it was loaded before. Publishing is
the map data workflow. A second run on one day uses the files the first one downloaded.
