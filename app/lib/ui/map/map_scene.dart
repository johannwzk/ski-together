import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../common/avatar.dart';
import '../format.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';
import 'map_tag.dart';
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

/// Not part of the map style: added with the first tag.
const tagSource = 'tags';

/// What a map shows on top of the landscape.
@immutable
class MapScene {
  const MapScene({
    required this.skiMap,
    this.coloring = PisteColoring.difficulty,
    this.track = const [],
    this.people = const [],
    this.me,
    this.meColor = 0x1E88E5,
    this.meet,
    this.meetLabel = '',
    this.highlight,
    this.tags = const [],
  });

  final SkiMap skiMap;
  final PisteColoring coloring;
  final List<TrackLine> track;

  /// The last one is drawn on top.
  final List<MapPerson> people;

  /// Own position when the phone's own location dot is not used.
  final GeoPoint? me;
  final int meColor;
  final GeoPoint? meet;
  final String meetLabel;

  /// Lift, piste or run that was tapped.
  final List<GeoPoint>? highlight;

  /// On top of everything. Where two would cover each other, only one is drawn.
  final List<MapTag> tags;

  /// GeoJSON for each source of the map style. Compare the [keys] first: only
  /// sources whose key changed have to be sent again.
  Map<String, Object? Function()> sources({required bool dark}) => {
    'pistes': () => _collection([for (final p in skiMap.pistes) _piste(p, dark)]),
    'steepness': () => _collection([
      if (coloring == PisteColoring.steepness)
        for (final p in skiMap.pistes) ..._steepness(p, dark),
    ]),
    'lifts': () => _collection([
      for (final l in skiMap.lifts)
        _line(l.line, {'name': liftTitle(l), 'named': l.name != null || l.ref != null}),
    ]),
    'stations': () => _collection([
      for (final l in skiMap.lifts) ...[_point(l.bottom), _point(l.top)],
    ]),
    'huts': () => _collection([
      for (final p in skiMap.places)
        _point(p.point, {
          'icon': placeImage(p.kind),
          'name': p.name ?? '',
          'toilets': p.kind == PlaceKind.toilets,
        }),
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
    'highlight': () => _collection([if (highlight != null) _line(highlight!, const {})]),
    tagSource: () => _collection([
      for (final (i, t) in tags.indexed) _point(t.at, {'icon': t.icon, 'order': i}),
    ]),
  };

  Map<String, Object?> get keys => {
    'pistes': skiMap,
    'steepness': (skiMap, coloring),
    'lifts': skiMap,
    'stations': skiMap,
    'huts': skiMap,
    'track': track,
    'people': _ListKey(people),
    'me': (me, meColor),
    'meet': (meet, meetLabel),
    'highlight': highlight,
    tagSource: _ListKey(tags),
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

List<double> _xy(GeoPoint p) => [p.lon, p.lat];

Map<String, Object?> _point(GeoPoint p, [Map<String, Object?> properties = const {}]) => {
  'type': 'Feature',
  'properties': properties,
  'geometry': {'type': 'Point', 'coordinates': _xy(p)},
};

Map<String, Object?> _line(List<GeoPoint> line, Map<String, Object?> properties) => {
  'type': 'Feature',
  'properties': properties,
  'geometry': {
    'type': 'LineString',
    'coordinates': [for (final p in line) _xy(p)],
  },
};

Map<String, Object?> _tracks(List<TrackLine> lines) => _collection([
  for (final t in lines)
    if (t.points.length > 1)
      _line(t.points, {'color': hex(t.color), 'casing': hex(t.casing), 'width': t.width}),
]);

Map<String, Object?> _piste(Piste p, bool dark) {
  final properties = {
    'color': hex(difficultyColor(p.difficulty, dark: dark)),
    'casing': hex(difficultyCasing(p.difficulty, dark: dark)),
    'marked': p.difficulty != Difficulty.freeride && p.difficulty != Difficulty.extreme,
    'ref': p.ref ?? '',
    'name': [?p.ref, if (p.name != p.ref) ?p.name].join('  '),
    'area': p.isArea,
  };
  if (!p.isArea) return _line(p.line, properties);
  return {
    'type': 'Feature',
    'properties': properties,
    'geometry': {
      'type': 'Polygon',
      'coordinates': [
        [for (final q in p.line) _xy(q), if (p.line.first != p.line.last) _xy(p.line.first)],
      ],
    },
  };
}

/// The piste cut into pieces of similar steepness.
List<Map<String, Object?>> _steepness(Piste piste, bool dark) {
  if (piste.isArea) return const [];
  final slope = pisteSlope(piste);
  if (slope == null) return const [];
  final colors = steepnessSteps.colors(dark: dark);
  final out = <Map<String, Object?>>[];
  var piece = [piste.line.first];
  var step = -1;
  void flush() {
    if (piece.length > 1 && step >= 0) out.add(_line(piece, {'color': hex(colors[step])}));
  }

  var along = 0.0;
  for (var i = 0; i + 1 < piste.line.length; i++) {
    final a = piste.line[i], b = piste.line[i + 1];
    final len = distanceM(a, b);
    // Long straight pieces are cut too, or their steepness would be averaged away.
    final cuts = (len / slope.stepM).ceil().clamp(1, 200);
    for (var c = 0; c < cuts; c++) {
      final mid = along + len * (c + 0.5) / cuts;
      final deg = slope.stepsDeg[(mid / slope.stepM).floor().clamp(0, slope.stepsDeg.length - 1)];
      final now = steepnessSteps.stepOf(deg);
      if (now != step) {
        flush();
        piece = [piece.last];
        step = now;
      }
      final t = (c + 1) / cuts;
      piece.add(GeoPoint(a.lat + (b.lat - a.lat) * t, a.lon + (b.lon - a.lon) * t));
    }
    along += len;
  }
  flush();
  return out;
}
