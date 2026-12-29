import 'dart:math' as math;
import 'dart:ui';

import 'package:ski_core/ski_core.dart';

import '../map/map_scene.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';

/// Clearly wider than a piste on a faded map.
const _runWidth = 1.7, _liftWidth = 1.1;

/// Speed at each point in m/s: from the GPS chip, else from the positions
/// around it, smoothed over a few seconds.
List<double> speedsOf(List<TrackPoint> points) => [
  for (var i = 0; i < points.length; i++) points[i].speed ?? _speedAround(points, i),
];

double _speedAround(List<TrackPoint> points, int i) {
  var a = i, b = i;
  while (a > 0 && points[i].time.difference(points[a].time).inSeconds < 4) {
    a--;
  }
  while (b < points.length - 1 && points[b].time.difference(points[i].time).inSeconds < 4) {
    b++;
  }
  final s = points[b].time.difference(points[a].time).inMilliseconds / 1000;
  return s <= 0 ? 0 : distanceM(points[a].geo, points[b].geo) / s;
}

/// Steepness at each point in degrees, over about 60 m around it.
List<double> slopesOf(List<TrackPoint> points) {
  final along = List.filled(points.length, 0.0);
  for (var i = 1; i < points.length; i++) {
    along[i] = along[i - 1] + distanceM(points[i - 1].geo, points[i].geo);
  }
  final out = List.filled(points.length, 0.0);
  var a = 0, b = 0;
  for (var i = 0; i < points.length; i++) {
    while (a < i && along[i] - along[a] > 30) {
      a++;
    }
    b = math.max(b, i);
    while (b < points.length - 1 && along[b] - along[i] < 30) {
      b++;
    }
    final far = along[b] - along[a];
    final down = (points[a].ele ?? 0) - (points[b].ele ?? 0);
    out[i] = far < 10 ? 0 : math.max(0, math.atan(down / far) * 180 / math.pi);
  }
  return out;
}

/// The track of a run cut into pieces of one colour each.
List<TrackLine> coloredTrack(List<TrackPoint> points, ColorSteps steps, {required bool dark}) {
  if (points.length < 2) return const [];
  final values = identical(steps, speedSteps) ? speedsOf(points) : slopesOf(points);
  final colors = steps.colors(dark: dark);
  final casing = dark ? const Color(0xFF0B1217) : SkiColors.light.ink;
  final out = <TrackLine>[];
  var piece = [points.first.geo];
  var step = steps.stepOf(values.first);
  for (var i = 1; i < points.length; i++) {
    final now = steps.stepOf(values[i]);
    if (distanceM(piece.last, points[i].geo) > 4 || i == points.length - 1) {
      piece.add(points[i].geo);
    }
    // Very short pieces only flicker.
    if (now != step && piece.length > 3) {
      out.add(TrackLine(piece, colors[step], casing: casing, width: _runWidth));
      piece = [piece.last];
      step = now;
    }
  }
  if (piece.length > 1) out.add(TrackLine(piece, colors[step], casing: casing, width: _runWidth));
  return out;
}

/// A whole day: runs coloured, lifts as quiet grey lines.
List<TrackLine> dayTrack(
  List<TrackPoint> points,
  List<Segment> segments,
  ColorSteps steps, {
  required bool dark,
}) {
  final colors = dark ? SkiColors.dark : SkiColors.light;
  return [
    for (final s in segments)
      if (s.kind == SegmentKind.lift)
        TrackLine(
          [
            for (var i = s.startIndex; i <= s.endIndex; i += 5) points[i].geo,
            points[s.endIndex].geo,
          ],
          colors.lift,
          casing: colors.surface,
          width: _liftWidth,
        ),
    for (final s in segments)
      if (s.kind == SegmentKind.run)
        ...coloredTrack(points.sublist(s.startIndex, s.endIndex + 1), steps, dark: dark),
  ];
}
