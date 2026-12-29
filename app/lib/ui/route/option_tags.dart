import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:ski_core/ski_core.dart';

import '../map/map_camera.dart';
import '../map/map_tag.dart';

/// More than this many would hide the map.
const _most = 3;

/// Finds a place on its line for the tag of each option, where it is clear which
/// line is meant and no tag covers another. Options without such a place get none.
///
/// [free] is the part of a map of [size] that nothing covers, [pin] a place to
/// keep clear.
Map<String, MapTag> placeTags(
  List<RouteOption> options, {
  required MapTag Function(RouteOption option, GeoPoint at) tagOf,
  required MapCamera camera,
  required Size size,
  required Rect free,
  GeoPoint? pin,
}) {
  final onMap = [
    for (final o in options)
      if (!o.down) o,
  ];
  final lines = {
    for (final o in onMap) o: [for (final p in o.line) camera.project(p, size)],
  };
  final taken = [
    if (pin != null)
      Rect.fromCenter(
        center: camera.project(pin, size) - const Offset(0, 20),
        width: 48,
        height: 72,
      ),
  ];
  final tags = <String, MapTag>{};
  for (final option in onMap) {
    if (tags.length == _most) break;
    final line = lines[option]!;
    final box = tagOf(option, option.line.first).size;
    Offset? best;
    var most = double.negativeInfinity;
    for (var share = 0.2; share <= 0.81; share += 0.05) {
      final at = _along(line, share);
      final rect = Rect.fromCenter(center: at, width: box.width + 8, height: box.height + 8);
      if (!free.contains(rect.topLeft) || !free.contains(rect.bottomRight)) continue;
      if (taken.any(rect.overlaps)) continue;
      var clear = 60.0;
      for (final other in onMap) {
        if (other != option) clear = math.min(clear, _distance(at, lines[other]!));
      }
      final score = clear - (share - 0.5).abs() * 40;
      if (score <= most) continue;
      most = score;
      best = at;
    }
    if (best == null) continue;
    taken.add(Rect.fromCenter(center: best, width: box.width + 8, height: box.height + 8));
    tags[option.featureId] = tagOf(option, camera.unproject(best, size));
  }
  return tags;
}

/// The point after [share] of the length of [line].
Offset _along(List<Offset> line, double share) {
  var left = share * [for (var i = 1; i < line.length; i++) (line[i] - line[i - 1]).distance].sum;
  for (var i = 1; i < line.length; i++) {
    final step = (line[i] - line[i - 1]).distance;
    if (step > 0 && left <= step) return Offset.lerp(line[i - 1], line[i], left / step)!;
    left -= step;
  }
  return line.last;
}

double _distance(Offset p, List<Offset> line) {
  var least = double.infinity;
  for (var i = 1; i < line.length; i++) {
    final a = line[i - 1], ab = line[i] - a, ap = p - a;
    final t = ab.distanceSquared == 0
        ? 0.0
        : ((ap.dx * ab.dx + ap.dy * ab.dy) / ab.distanceSquared).clamp(0.0, 1.0);
    least = math.min(least, (ap - ab * t).distance);
  }
  return least;
}

extension on List<double> {
  double get sum => fold(0, (a, b) => a + b);
}
