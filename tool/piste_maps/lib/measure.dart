import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';

/// How well places are put when the lift or piste they are on is left out and only its
/// neighbours are known.
class Quality {
  Quality(this.off, this.shown, this.far, this.right, this.joins, this.badJoins);

  /// Of the places that would be shown, how far off, sorted.
  final List<double> off;
  final int shown;

  /// Shown places that are more than 0.01 widths off: the ones to look at by eye.
  final List<({String id, double t, double off})> far;

  Iterable<({String id, double t, double off})> get wrong => far.where((f) => f.off > 0.03);

  /// Shown places that are nearest to their own line.
  final int right;

  /// Ends of lifts and pistes that touch another one, and those which are further apart
  /// on the picture than 0.015 widths.
  final int joins;
  final List<String> badJoins;

  int get tried => off.length;

  static Quality of(PanoramaPlacer placer) {
    final off = <double>[], badJoins = <String>[], far = <({String id, double t, double off})>[];
    var shown = 0, right = 0, joins = 0;
    for (final id in placer.pairedIds) {
      final geo = lineOf(placer.map, id);
      final n = math.max(2, (lineLengthM(geo) / 200).round());
      final painted = placer.along(id)!;
      for (var i = 0; i <= n; i++) {
        final p = pointAt(geo, i / n), guess = placer.placeWithout(p, id);
        final truth = placer.place(p, on: id)?.at;
        if (guess == null || truth == null) continue;
        final d = guess.at.distanceTo(truth);
        off.add(d);
        if (guess.errorWidths > PanoramaPlacer.maxErrorWidths) continue;
        shown++;
        if (d > 0.01) far.add((id: id, t: i / n, off: d));
        final nearest = placer.touch(guess.at, withinWidths: 1).firstOrNull;
        // Where lines meet, either is right.
        if (nearest != null &&
            (nearest.id == id ||
                projectOnLine(p, lineOf(placer.map, nearest.id))!.distanceM <
                    PanoramaPlacer.onLineM)) {
          right++;
        }
      }
      for (final (end, at) in [(geo.first, painted.first), (geo.last, painted.last)]) {
        for (final other in placer.pairedIds) {
          if (other == id) continue;
          final line = lineOf(placer.map, other), here = projectOnLine(end, line)!;
          if (here.distanceM > 12) continue;
          joins++;
          final there = placer.along(other, from: here.fraction, to: here.fraction)!.first;
          final gap = there.distanceTo(at);
          if (gap > 0.015) badJoins.add('$id–$other ${(gap * 100).toStringAsFixed(1)}%');
        }
      }
    }
    return Quality(off..sort(), shown, far, right, joins, badJoins);
  }

  String part(double q) =>
      off.isEmpty ? '-' : '${(off[((off.length - 1) * q).round()] * 100).toStringAsFixed(2)} %';

  @override
  String toString() =>
      'left out: median ${part(0.5)}, 90 % within ${part(0.9)} of the width, $tried places\n'
      'shown: $shown, of these ${wrong.length} more than 3 % off${wrong.map((f) => ' ${f.id} at ${f.t.toStringAsFixed(2)}').join(',')}, $right on the right line\n'
      'joins: $joins, of these ${badJoins.length} torn apart';
}

List<GeoPoint> lineOf(SkiMap map, String id) => map.liftById[id]?.line ?? map.pisteById[id]!.line;

GeoPoint pointAt(List<GeoPoint> line, double t) {
  var rest = lineLengthM(line) * t;
  for (var i = 0; i + 1 < line.length; i++) {
    final a = line[i], b = line[i + 1], d = distanceM(a, b);
    if (rest <= d && d > 0) {
      return GeoPoint(a.lat + (b.lat - a.lat) * rest / d, a.lon + (b.lon - a.lon) * rest / d);
    }
    rest -= d;
  }
  return line.last;
}
