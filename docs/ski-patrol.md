# Numbers of the ski patrols

The help page and a friend's call for help have a button with the number of the ski patrol that
looks after that place. It opens the phone's dialler with the number in it; the app never calls by
itself and has no permission to. 112 always comes first.

The list is [`app/assets/patrol.json`](../app/assets/patrol.json), one fact on each line. It comes
with the app, so it is there without reception from the first moment on. The same file is published
next to the map data, and the app looks there for a newer one at most once a day, so a wrong number
can be corrected without a new version of the app. The higher `version` counts.

## When a number counts

A wrong or dead number is worse than none. So a number is only in the list when

- it stands on the ski area's **own** page or printed piste plan,
- it is called ski patrol, piste rescue, Pistenrettung, secours des pistes, soccorso piste or SOS
  there (`says` has the words), not "info", "office" or "cash desk",
- the page is live, or the printed document is from this season or the last one,
- no other official page says something else.

What somebody did not see on such a page is left out, never guessed. A number that somebody reads
on a sign can be typed in on the help page. It stays on that phone.

## Changing the list

| Field | |
| --- | --- |
| `name` | as on the signs, unique |
| `number` | international, as written there. Without it, the entry only keeps the neighbours' patrol from being offered for this place |
| `says`, `source`, `seen` | the words on the page, its address, and the day on which somebody looked |
| `areas` | ids from [`areas.json`](https://johannwzk.github.io/ski-together/areas.json) |
| `near` | some places, where one area of the map has several patrols: each lift and run goes to the nearest |
| `points` | filled in from the map, never by hand |

1. Change the entry and **raise `version`** (the day, like `20270315`), or phones keep the old list.
2. For a new entry or other `areas` or `near`, in `tool/map_data`:
   `dart run bin/patrol_points.dart out/cells ../../app/assets/patrol.json`
3. `dart test test/patrol_test.dart` in `packages/core`.
4. Run the workflow "Map data" after the merge, or wait for its weekly run.

All numbers should be looked at again before each winter.

`points` come from OpenStreetMap (© OpenStreetMap contributors, ODbL), like the map. The numbers are
facts from the pages in `source`.

## Is there no open source for this?

None that would do (looked at on 31 December 2026). In OpenStreetMap `emergency=ski_patrol` is on 3
objects in the whole world and `proposed:amenity=ski_patrol` on 14, with hardly any phone number.
OpenSkiMap is made from that and has no field for it. So the list is made by hand.

## Looked at and left out

**They had a number, but not a sure one**

| Area | Why |
| --- | --- |
| Laax | only on plans up to 2024/25 that somebody else hosts; the operator's pages refuse automated readers |
| Disentis | only on a sheet from 2023 |
| Châtel | called "Service des pistes", and the plans disagree |
| Stuben | only on an old page that is not kept up any more |
| Corviglia, Corvatsch, Diavolezza | only on the page of an event or in search results |
| Aletsch Arena | a number, but not called ski patrol; their page says 144 |

**They ask people to call the emergency number**

- Austria, 140: Zillertal Arena, SkiWelt, KitzSki, Gurgl, Kaunertal Glacier, Pitztal, Nassfeld,
  Mayrhofen
- Switzerland, 144: Arosa Lenzerheide, Aletsch Arena, Oeschinensee
- France, 112: Chamonix, Valmorel
- Italy, 112: Madonna di Campiglio with Pinzolo and Folgarida-Marilleva, Livigno, Val Gardena
- Germany, 112 (Bergwacht): no area with a number of its own was found, among them
  Garmisch/Zugspitze, Oberstdorf, Winterberg and Feldberg

**Only an app or numbers on the poles**: Pizol, Gstaad, Verbier, Titlis, Brunni, Scuol

**Only an office or a general number**: Saalbach, Stubai Glacier, Flachau/Wagrain, Zauchensee,
Hochkönig, Ski amadé

**Nothing found on their pages**

- Austria: Obertauern, Schladming, Schmitten, Kitzsteinhorn, Hintertux, Hochzillertal, Bad
  Kleinkirchheim, Damüls-Mellau, Diedamskopf, Brandnertal, Golm, Nauders, Hochzeiger, Kleinwalsertal
- Switzerland: Adelboden-Lenk, Flumserberg, Savognin, Obersaxen, Brigels, Splügen,
  Meiringen-Hasliberg, Melchsee-Frutt, Stoos, Hoch-Ybrig, Leukerbad, Belalp, Crans-Montana, Nendaz,
  Veysonnaz, Anzère, Grimentz-Zinal
- France: Megève, Saint-Gervais, Les Contamines, Combloux, Les Saisies, Les Houches, Les Sybelles,
  Valloire, Montgenèvre, Vars/Risoul, Pra Loup, Tignes, Piau, Le Dévoluy
- Italy: Cervinia, Courmayeur, La Thuile, Pila, Monterosa, Vialattea, Bardonecchia, Tonale, Alta
  Badia, Kronplatz

"Nothing found" does not mean that there is none. Somebody who reads it on a sign or a piste plan of
this winter is welcome to add it.
