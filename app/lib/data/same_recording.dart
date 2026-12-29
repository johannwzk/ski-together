import 'dart:math';

import 'package:ski_core/ski_core.dart';

/// Whether two tracks were recorded on the same way at the same time: the same file once more, a
/// shortened or thinned-out copy, or a second app or device in the same pocket.
///
/// Friends share lifts and huts, so only moments on the move count, and nearly all must agree.
bool sameRecording(List<TrackPoint> a, List<TrackPoint> b) {
  if (_near(a.first.time, b.first.time) && _near(a.last.time, b.last.time)) return true;
  final from = a.first.time.isAfter(b.first.time) ? a.first.time : b.first.time;
  final to = a.last.time.isBefore(b.last.time) ? a.last.time : b.last.time;
  List<TrackPoint> between(List<TrackPoint> all) => [
    for (final p in all)
      if (!p.time.isBefore(from) && !p.time.isAfter(to)) p,
  ];
  // At the times of the one with fewer points, the other one is known well.
  final inA = between(a), inB = between(b);
  final (few, many) = inA.length <= inB.length ? (inA, b) : (inB, a);

  final distances = <double>[];
  final step = max(1, few.length ~/ 500);
  var j = 0;
  for (var i = step; i < few.length; i += step) {
    final p = few[i], before = few[i - 1];
    final seconds = _seconds(before, p);
    if (seconds <= 0 || distanceM(before.geo, p.geo) / seconds < 0.5) continue;
    while (j + 2 < many.length && !many[j + 1].time.isAfter(p.time)) {
      j++;
    }
    final at = _placeAt(many[j], many[j + 1], p.time);
    if (at != null) distances.add(distanceM(at, p.geo));
  }
  if (distances.length < 20) return false;
  distances.sort();
  return distances[distances.length ~/ 2] < 30 && distances[distances.length * 4 ~/ 5] < 50;
}

/// The parts of [track] during which [other] knows nothing, if it is worth keeping them: ten
/// minutes or longer, and not in one place. In time order.
List<List<TrackPoint>> missingIn(List<TrackPoint> other, List<TrackPoint> track) {
  final parts = <List<TrackPoint>>[];
  var open = false;
  var j = 0;
  for (final p in track) {
    while (j + 1 < other.length && !other[j + 1].time.isAfter(p.time)) {
      j++;
    }
    final before = other[j], after = other[min(j + 1, other.length - 1)];
    final known =
        !p.time.isBefore(before.time) &&
        !p.time.isAfter(after.time) &&
        // Some apps write nothing while the person stands still.
        (_seconds(before, after) <= 300 || distanceM(before.geo, after.geo) <= 100);
    if (known) {
      open = false;
    } else {
      if (!open) parts.add([]);
      open = true;
      parts.last.add(p);
    }
  }
  return parts.where((part) => _seconds(part.first, part.last) >= 600 && _moves(part)).toList();
}

/// How much a track tells: many points, and more than the bare place in each.
double detailOf(List<TrackPoint> track) => track.fold(
  0,
  (sum, p) =>
      sum +
      1 +
      (p.speed == null ? 0 : 0.5) +
      (p.accuracy == null ? 0 : 0.5) +
      (p.pressure == null ? 0 : 0.5),
);

bool _near(DateTime a, DateTime b) => a.difference(b).inMilliseconds.abs() <= 2000;

double _seconds(TrackPoint a, TrackPoint b) => b.time.difference(a.time).inMilliseconds / 1000;

GeoPoint? _placeAt(TrackPoint a, TrackPoint b, DateTime time) {
  if (_near(a.time, time)) return a.geo;
  if (_near(b.time, time)) return b.geo;
  final whole = _seconds(a, b);
  final part = time.difference(a.time).inMilliseconds / 1000 / whole;
  if (part < 0 || part > 1) return null;
  if (whole > 30 && distanceM(a.geo, b.geo) > 50) return null;
  return GeoPoint(a.lat + (b.lat - a.lat) * part, a.lon + (b.lon - a.lon) * part);
}

bool _moves(List<TrackPoint> part) => part.any((p) => distanceM(part.first.geo, p.geo) >= 300);
