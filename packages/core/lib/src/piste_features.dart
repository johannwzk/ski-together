import 'geo.dart';
import 'map_lines.dart';
import 'ski_map.dart';

/// Pistes and lifts as GeoJSON for the map style, the same in the app and on the
/// web page.
typedef GeoJsonFeature = Map<String, Object?>;

/// Colours of a difficulty as "#rrggbb": line, rim, and words about it.
typedef PisteColors = ({String color, String casing, String ink});

/// The grounds of piste numbers come in as many widths.
const pisteSignWidths = 4;

/// Image names: the ground for a number of so many letters, and the arrowhead,
/// both in the colour of the piste.
String pisteSignImage(String color, int letters) => 'sign-$color-$letters';
String pisteHeadImage(String color) => 'head-$color';

/// To the breadth of a hand, which keeps the data for the map short.
double _short(double degrees) => (degrees * 1e6).roundToDouble() / 1e6;

List<double> geoJsonAt(GeoPoint p) => [_short(p.lon), _short(p.lat)];

GeoJsonFeature geoJsonLine(List<GeoPoint> line, [Map<String, Object?> properties = const {}]) => {
      'type': 'Feature',
      'properties': properties,
      'geometry': {
        'type': 'LineString',
        'coordinates': [for (final p in line) geoJsonAt(p)],
      },
    };

final _drawn = Expando<List<DrawnLine>>();

/// The pistes of [map] as they are drawn, with round bends.
List<DrawnLine> drawnPistes(SkiMap map) => _drawn[map] ??= roundedLines(
      [for (final p in map.pistes) p.line],
      stations: [
        for (final l in map.lifts) ...[l.bottom, l.top],
      ],
    );

/// Whether [piste] is harder than [hardest], the hardest one somebody likes.
/// Nobody knows about one without a colour, so it does not count.
bool isHarder(Piste piste, Difficulty? hardest) =>
    hardest != null &&
    piste.difficulty != Difficulty.unknown &&
    piste.difficulty.index > hardest.index;

/// Source "pistes". With [plain] arrows and areas have no colour of their own, so
/// that nobody takes it for a steepness. Those harder than [hardest] are to be pale.
List<GeoJsonFeature> pisteFeatures(
  SkiMap map,
  PisteColors Function(Difficulty) colorsOf, {
  bool plain = false,
  Difficulty? hardest,
}) =>
    [
      for (final (i, p) in map.pistes.indexed)
        _piste(
          p,
          drawnPistes(map)[i].points,
          colorsOf(plain && p.isArea ? Difficulty.unknown : p.difficulty),
          head: colorsOf(plain ? Difficulty.advanced : p.difficulty),
          pale: isHarder(p, hardest),
        ),
    ];

GeoJsonFeature _piste(
  Piste p,
  List<GeoPoint> line,
  PisteColors colors, {
  required PisteColors head,
  required bool pale,
}) {
  final number = pisteSign(p).number;
  final properties = {
    'color': colors.color,
    'casing': colors.casing,
    'marked': p.difficulty != Difficulty.freeride && p.difficulty != Difficulty.extreme,
    'number': number,
    'sign': pisteSignImage(colors.color, number.length.clamp(1, pisteSignWidths)),
    'head': pisteHeadImage(head.color),
    'area': p.isArea,
    if (pale) 'pale': true,
  };
  if (!p.isArea) return geoJsonLine(line, properties);
  return {
    'type': 'Feature',
    'properties': properties,
    'geometry': {
      'type': 'Polygon',
      'coordinates': [
        [for (final q in line) geoJsonAt(q), if (line.first != line.last) geoJsonAt(line.first)],
      ],
    },
  };
}

/// Source "piste-names": a line to write on for every straight stretch of a
/// piste with a name. Those harder than [hardest] are to be pale.
List<GeoJsonFeature> pisteNameFeatures(
  SkiMap map,
  PisteColors Function(Difficulty) colorsOf, {
  Difficulty? hardest,
}) =>
    [
      for (final p in map.pistes)
        if (pisteSign(p).name case final name when !p.isArea && name.isNotEmpty)
          for (final base in labelBases(p.line))
            geoJsonLine(base, {
              'name': name,
              'color': colorsOf(p.difficulty).ink,
              if (isHarder(p, hardest)) 'pale': true,
            }),
    ];
