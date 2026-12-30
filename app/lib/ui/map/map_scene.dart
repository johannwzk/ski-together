import 'dart:collection';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/avatar.dart';
import '../format.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';
import '../together/meet_title.dart';
import 'place_sign.dart';

enum PisteColoring { difficulty, steepness }

/// A piece of a recorded track in one colour.
@immutable
class TrackLine {
  const TrackLine(this.points, this.color, {this.casing = const Color(0xFFFFFFFF), this.width = 1});

  final List<GeoPoint> points;
  final Color color;
  final Color casing;

  /// Part of the usual width.
  final double width;
}

/// A person on the map. [note] replaces the name when the position is old.
@immutable
class MapPerson {
  const MapPerson({
    required this.id,
    required this.name,
    required this.color,
    required this.at,
    this.old = false,
    this.guessed = false,
    this.note,
  });

  final String id;
  final String name;
  final int color;
  final GeoPoint at;
  final bool old;

  /// Where they probably are now, drawn hollow.
  final bool guessed;
  final String? note;

  /// Name of the image drawn for this person, see `map_icons.dart`.
  String get icon {
    final look = guessed
        ? '-guessed'
        : old
        ? '-old'
        : '';
    return 'person-${initialsOf(name)}-${color.toRadixString(16)}$look';
  }

  @override
  bool operator ==(Object other) =>
      other is MapPerson &&
      other.id == id &&
      other.name == name &&
      other.color == color &&
      other.at == at &&
      other.old == old &&
      other.guessed == guessed &&
      other.note == note;

  @override
  int get hashCode => Object.hash(id, name, color, at, old, guessed, note);
}

/// What a map shows on top of the landscape.
@immutable
class MapScene {
  const MapScene({
    required this.skiMap,
    this.coloring = PisteColoring.difficulty,
    this.steepness = SteepnessColors.greenToRed,
    this.hardest,
    this.track = const [],
    this.people = const [],
    this.me,
    this.meColor = 0x1E88E5,
    this.meet,
    this.meetLabel = '',
    this.highlight = const [],
    this.marked,
    this.junctions = const [],
    this.spots = const [],
    this.ownPlaces = const [],
  });

  final SkiMap skiMap;
  final PisteColoring coloring;
  final SteepnessColors steepness;

  /// Pistes harder than this are pale.
  final Difficulty? hardest;
  final List<TrackLine> track;

  /// The last one is drawn on top.
  final List<MapPerson> people;

  /// Own position when the phone's own location dot is not used.
  final GeoPoint? me;
  final int meColor;
  final GeoPoint? meet;
  final String meetLabel;

  /// Lift, piste or run that was tapped or looked for, in as many lines as it has.
  final List<List<GeoPoint>> highlight;

  /// The hut or the like that [highlight] is a ring around, if it is one.
  final GeoPoint? marked;

  /// Where pistes meet, once they are known.
  final List<Junction> junctions;

  /// Places a finger has picked, and where the route shown goes to.
  final List<GeoPoint> spots;
  final List<OwnPlace> ownPlaces;

  /// GeoJSON for each source of the map style. Compare the [keys] first: only
  /// sources whose key changed have to be sent again.
  Map<String, Object? Function()> sources({required bool dark}) => {
    'pistes': () => _collection(
      pisteFeatures(
        skiMap,
        (d) => pisteColors(d, dark: dark),
        plain: coloring == PisteColoring.steepness,
        hardest: hardest,
      ),
    ),
    'steepness': () => _collection([
      if (coloring == PisteColoring.steepness)
        ..._steepness(skiMap, steepnessScale(steepness), dark: dark, hardest: hardest),
    ]),
    'piste-names': () =>
        _collection(pisteNameFeatures(skiMap, (d) => pisteColors(d, dark: dark), hardest: hardest)),
    'lifts': () => _collection([
      for (final l in skiMap.lifts)
        geoJsonLine(l.line, {'name': liftTitle(l), 'named': l.name != null || l.ref != null}),
    ]),
    'stations': () => _collection([
      for (final l in skiMap.lifts) ...[_point(l.bottom), _point(l.top)],
    ]),
    'junctions': () => _collection([for (final j in junctions) _point(j.at)]),
    'huts': () => _collection([
      for (final p in skiMap.places)
        _point(p.point, {
          'icon': placeImage(p.kind),
          'name': p.name ?? '',
          'toilets': p.kind == PlaceKind.toilets,
        }),
    ]),
    'own-places': () => _collection([
      for (final p in ownPlaces) _point(p.at, {'name': meetTitle(p.label)}),
    ]),
    'track': () => _tracks(track),
    'people': () => _collection([
      for (final (i, p) in people.indexed)
        _point(p.at, {'icon': p.icon, 'label': p.note ?? p.name, 'order': i}),
    ]),
    'me': () => _collection([
      if (me != null) _point(me!, {'color': hex(memberColor(meColor))}),
    ]),
    'meet': () => _collection([
      if (meet != null) _point(meet!, {'label': meetLabel}),
    ]),
    'highlight': () => _collection([
      for (final line in highlight) geoJsonLine(roundedLine(line).points, const {}),
    ]),
    'spot': () => _collection([for (final at in spots) _point(at)]),
  };

  Map<String, Object?> get keys => {
    'pistes': (skiMap, coloring, hardest),
    'steepness': (skiMap, coloring, steepness, hardest),
    'piste-names': (skiMap, hardest),
    'lifts': skiMap,
    'stations': skiMap,
    'junctions': _ListKey(junctions),
    'huts': skiMap,
    'own-places': _ListKey(ownPlaces),
    'track': track,
    'people': _ListKey(people),
    'me': (me, meColor),
    'meet': (meet, meetLabel),
    'highlight': _ListKey(highlight),
    'spot': _ListKey(spots),
  };
}

/// Lists are equal when their elements are.
class _ListKey {
  const _ListKey(this.list);
  final List<Object> list;

  @override
  bool operator ==(Object other) => other is _ListKey && listEquals(other.list, list);

  @override
  int get hashCode => Object.hashAll(list);
}

Map<String, Object?> _collection(List<Map<String, Object?>> features) => {
  'type': 'FeatureCollection',
  'features': features,
};

Map<String, Object?> _point(GeoPoint p, [Map<String, Object?> properties = const {}]) => {
  'type': 'Feature',
  'properties': properties,
  'geometry': {'type': 'Point', 'coordinates': geoJsonAt(p)},
};

Map<String, Object?> _tracks(List<TrackLine> lines) => _collection([
  for (final t in lines)
    if (t.points.length > 1)
      geoJsonLine(t.points, {'color': hex(t.color), 'casing': hex(t.casing), 'width': t.width}),
]);

/// The pistes cut into pieces of one shade each. All pieces of a shade are one
/// feature, as a big ski area has far more pieces than a phone takes as features.
List<Map<String, Object?>> _steepness(
  SkiMap skiMap,
  ColorScale scale, {
  required bool dark,
  required Difficulty? hardest,
}) {
  final harder = SplayTreeMap<int, List<Object>>(), usual = SplayTreeMap<int, List<Object>>();
  for (final (i, p) in skiMap.pistes.indexed) {
    _addShades(isHarder(p, hardest) ? harder : usual, p, drawnPistes(skiMap)[i], scale);
  }
  return [
    for (final shades in [harder, usual])
      for (final MapEntry(key: shade, value: lines) in shades.entries)
        {
          'type': 'Feature',
          'properties': {
            'color': hex(scale.shade(shade, dark: dark)),
            if (shades == harder) 'pale': true,
          },
          'geometry': {'type': 'MultiLineString', 'coordinates': lines},
        },
  ];
}

void _addShades(Map<int, List<Object>> shades, Piste piste, DrawnLine drawn, ColorScale scale) {
  if (piste.isArea) return;
  final slope = pisteSlope(piste);
  if (slope == null) return;
  var piece = [drawn.points.first];
  var shade = -1;
  void flush() {
    if (piece.length > 1) {
      shades.putIfAbsent(shade, () => []).add([for (final p in piece) geoJsonAt(p)]);
    }
  }

  for (var i = 0; i + 1 < drawn.points.length; i++) {
    final a = drawn.points[i], b = drawn.points[i + 1];
    final from = drawn.alongM[i], length = drawn.alongM[i + 1] - from;
    // Long straight pieces are cut too, or their steepness would be averaged away.
    final cuts = (length / slope.stepM * 2).ceil().clamp(1, 400);
    for (var c = 0; c < cuts; c++) {
      final now = scale.shadeOf(_steepnessAt(slope, from + length * (c + 0.5) / cuts));
      if (now == shade) continue;
      final t = c / cuts;
      final cut = c == 0 ? a : GeoPoint(a.lat + (b.lat - a.lat) * t, a.lon + (b.lon - a.lon) * t);
      if (piece.last != cut) piece.add(cut);
      flush();
      piece = [cut];
      shade = now;
    }
    piece.add(b);
  }
  flush();
}

/// Degrees at a place on the piste, flowing from one step to the next.
double _steepnessAt(SlopeProfile slope, double alongM) {
  final steps = slope.stepsDeg;
  final at = (alongM / slope.stepM - 0.5).clamp(0.0, steps.length - 1.0);
  final i = at.floor(), next = i + 1 < steps.length ? i + 1 : i;
  return steps[i] + (steps[next] - steps[i]) * (at - i);
}
