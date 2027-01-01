import 'dart:math' as math;

import 'geo.dart';
import 'map_data.dart' show packLine, unpackLine;
import 'ski_map.dart';

/// The ski patrol of one ski area, or of the part of it that one station looks after.
class SkiPatrol {
  const SkiPatrol({
    required this.id,
    required this.name,
    required this.points,
    this.number,
    this.areas = const [],
    this.source,
    this.seen,
  });

  /// As in [toJson]. Throws a [FormatException] when something is missing, or when the
  /// number could not be one: a wrong number is worse than none.
  factory SkiPatrol.fromJson(Map<String, Object?> j) {
    final number = j['number'] as String?;
    if (number != null && !looksLikePatrolNumber(number)) {
      throw FormatException('Not a phone number', number);
    }
    try {
      final name = j['name'] as String;
      final points = unpackLine(j['points'] as String);
      if (points.isEmpty) throw FormatException('Nowhere', name);
      return SkiPatrol(
        id: j['id'] as String? ?? name,
        name: name,
        points: points,
        number: number,
        areas: (j['areas'] as List? ?? const []).cast<String>().toList(),
        source: j['source'] as String?,
        seen: switch (j['seen']) {
          final String day => DateTime.tryParse(day),
          _ => null,
        },
      );
    } on TypeError {
      throw const FormatException('Damaged ski patrol');
    }
  }

  final String id;

  /// What people call the place, which also is on its signs.
  final String name;

  /// Places along its lifts and runs, a few hundred metres from each other.
  final List<GeoPoint> points;

  /// As people read it. Null where no number is known, so that the patrol of the
  /// neighbours is not taken for the one that looks after this place.
  final String? number;

  /// Ids as in [SkiArea].
  final List<String> areas;

  /// The page of the ski area that says so. Null for a number somebody typed in.
  final String? source;

  /// The day on which it was there.
  final DateTime? seen;

  /// What a phone dials.
  String? get dial => number == null ? null : dialled(number!);

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'number': ?number,
    'areas': areas,
    'source': ?source,
    if (seen case final day?) 'seen': day.toIso8601String().substring(0, 10),
    'points': packLine(points),
  };

  /// How far [at] is from the nearest of the [points].
  double distanceFrom(GeoPoint at) => points.fold(double.infinity, (least, p) {
    // Counting degrees first spares the exact sum for areas in another country.
    if ((p.lat - at.lat).abs() > 0.2) return least;
    return math.min(least, distanceM(at, p));
  });
}

/// The digits of a number that is written for people: `+41 (0)81 417 66 60`.
///
/// The 0 in "+43 (0)1" is only for calls within the country. Without a country code it is
/// needed, and Italy's numbers keep it from abroad too.
String dialled(String number) {
  final all = number.replaceAll(RegExp('[^0-9+]'), '');
  if (!RegExp(r'^(\+|00)(?!39)').hasMatch(all)) return all;
  return number.replaceFirst(RegExp(r'\(0\)'), '').replaceAll(RegExp('[^0-9+]'), '');
}

/// Whether a phone could dial it and somebody means a place by it: three digits are on
/// some signs, and no number in the world has more than fifteen.
bool looksLikePatrolNumber(String number) =>
    RegExp(r'^[0-9+()/.\s\-\u2013\u00a0]+$').hasMatch(number) &&
    RegExp(r'^\+?[0-9]{3,15}$').hasMatch(dialled(number));

/// The ski patrols that are known, as this project publishes them.
class SkiPatrolList {
  const SkiPatrolList({this.version = 0, this.patrols = const []});

  /// Throws a [FormatException] for a file that only newer apps understand. An entry with
  /// a fault is left out.
  factory SkiPatrolList.fromJson(Object? json) {
    if (json case {'v': 1, 'version': final int version, 'patrols': final List entries}) {
      final patrols = <SkiPatrol>[];
      for (final entry in entries) {
        if (entry is! Map) continue;
        try {
          patrols.add(SkiPatrol.fromJson(entry.cast()));
        } on FormatException {
          // The others still count.
        }
      }
      return SkiPatrolList(version: version, patrols: patrols);
    }
    throw const FormatException('Not a list of ski patrols');
  }

  /// Grows with every change, so that an app knows whether the list that came with it or
  /// the one it fetched is newer.
  final int version;
  final List<SkiPatrol> patrols;
}

/// Somebody next to a run is still looked after by the same patrol. Further away, it is
/// not the slopes any more.
const patrolReachM = 2000.0;

/// Up to this much further away, it could just as well be the next patrol: on a ridge with
/// lifts on both sides, the map cannot know on which side somebody lies.
const _eitherM = 700.0;

/// Whom to call at [at], the nearest first, and a second one only where it could be either.
/// [own] numbers come before the [known] ones of the same place, which stay: a typing error must
/// not hide the right one. Empty far from all of them, and where no number is known.
List<SkiPatrol> patrolsAt(
  GeoPoint at, {
  required Iterable<SkiPatrol> known,
  Iterable<SkiPatrol> own = const [],
}) {
  final near = [
    for (final (rank, patrols) in [own, known].indexed)
      for (final patrol in patrols)
        if (patrol.distanceFrom(at) case final d when d <= patrolReachM)
          (patrol: patrol, rank: rank, d: d),
  ]..sort((a, b) => a.d == b.d ? a.rank.compareTo(b.rank) : a.d.compareTo(b.d));
  if (near.isEmpty) return const [];

  final out = <SkiPatrol>[];
  for (final (:patrol, rank: _, :d) in near) {
    if (d > near.first.d + _eitherM || out.length == 3) break;
    final said = out.any((o) => o.dial == patrol.dial);
    if (patrol.number != null && !said) out.add(patrol);
  }
  return out;
}

/// The ski area around [at] for which somebody could type in the number on the sign, with
/// no number yet. Null outside of all ski areas, as far as the phone knows.
SkiPatrol? patrolAreaAt(GeoPoint at, {required Iterable<SkiPatrol> known, SkiMap? map}) {
  final here = _mapAreaAt(at, map);
  SkiPatrol? nearest;
  var least = patrolReachM;
  for (final patrol in known) {
    // What the map says about the nearest run goes before a patrol across the valley.
    final elsewhere =
        patrol.areas.isNotEmpty && !patrol.areas.any(here?.ids.contains ?? (_) => true);
    if (elsewhere) continue;
    final d = patrol.distanceFrom(at);
    if (d < least) {
      nearest = patrol;
      least = d;
    }
  }
  if (nearest != null) {
    return SkiPatrol(
      id: nearest.id,
      name: nearest.name,
      areas: nearest.areas,
      points: nearest.points,
    );
  }
  return here?.area;
}

({Set<String> ids, SkiPatrol area})? _mapAreaAt(GeoPoint at, SkiMap? map) {
  if (map == null) return null;
  final lines = [
    for (final l in map.lifts) (areas: l.areaIds, line: l.line),
    for (final p in map.pistes) (areas: p.areaIds, line: p.line),
  ];
  final names = {for (final a in map.areas) a.id: a.name};
  Set<String>? ids;
  var least = patrolReachM;
  for (final (:areas, :line) in lines) {
    if (!areas.any(names.containsKey)) continue;
    for (final p in line) {
      // A degree is never more than 112 km.
      if ((p.lat - at.lat).abs() * 112000 > least + 1000) continue;
      final d = distanceM(at, p);
      if (d < least) {
        least = d;
        ids = areas.toSet();
      }
    }
  }
  if (ids == null) return null;
  // Large areas contain smaller ones, and a patrol belongs to the smaller.
  final size = {for (final id in ids.where(names.containsKey)) id: 0};
  for (final (:areas, line: _) in lines) {
    for (final id in areas) {
      if (size[id] case final n?) size[id] = n + 1;
    }
  }
  final id = size.entries.reduce((a, b) => b.value < a.value ? b : a).key;
  return (
    ids: ids,
    area: SkiPatrol(
      id: id,
      name: names[id]!,
      areas: [id],
      points: patrolPoints([
        for (final (:areas, :line) in lines)
          if (areas.contains(id)) line,
      ]),
    ),
  );
}

/// Points along the [lines], enough to tell how far somebody is from them.
List<GeoPoint> patrolPoints(Iterable<List<GeoPoint>> lines) {
  const apartM = 400.0;
  final out = <GeoPoint>[];
  final cells = <(int, int), List<GeoPoint>>{};
  void add(GeoPoint p) {
    // Cells of at least 400 m, also at 70 degrees north.
    final (y, x) = ((p.lat * 200).floor(), (p.lon * 90).floor());
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        if (cells[(y + dy, x + dx)]?.any((o) => distanceM(o, p) < apartM) ?? false) return;
      }
    }
    final point = GeoPoint(p.lat, p.lon);
    (cells[(y, x)] ??= []).add(point);
    out.add(point);
  }

  for (final line in lines) {
    for (var i = 0; i < line.length; i++) {
      add(line[i]);
      if (i + 1 == line.length) break;
      // Cableways only have a point where they turn.
      final (a, b) = (line[i], line[i + 1]);
      final steps = distanceM(a, b) ~/ 100;
      for (var s = 1; s < steps; s++) {
        final t = s / steps;
        add(GeoPoint(a.lat + (b.lat - a.lat) * t, a.lon + (b.lon - a.lon) * t));
      }
    }
  }
  return out;
}
