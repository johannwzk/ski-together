import 'dart:ui';

import 'package:ski_core/ski_core.dart';

import '../map/map_scene.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';
import 'day_track.dart';

/// Clearly wider than a piste on a faded map.
const _runWidth = 1.7, _liftWidth = 1.1;

/// A stretch of the track cut into pieces of one colour each.
List<TrackLine> coloredTrack(
  TrackProfile track,
  ColorSteps steps, {
  required double from,
  required double to,
  required bool dark,
}) {
  if (track.length < 2) return const [];
  final first = track.indexAt(from), last = track.indexAt(to);
  final values = identical(steps, speedSteps) ? track.speeds : track.slopes;
  int stepAt(int i) => steps.stepOf(values[i].isNaN ? 0 : values[i]);
  final colors = steps.colors(dark: dark);
  final casing = dark ? const Color(0xFF0B1217) : SkiColors.light.ink;
  final out = <TrackLine>[];
  var piece = [track.geo(first)];
  var step = stepAt(first);
  for (var i = first + 1; i <= last; i++) {
    final at = track.geo(i);
    if (distanceM(piece.last, at) > 4 || i == last) piece.add(at);
    // Very short pieces only flicker.
    final now = stepAt(i);
    if (now != step && piece.length > 3) {
      out.add(TrackLine(piece, colors[step], casing: casing, width: _runWidth));
      piece = [piece.last];
      step = now;
    }
  }
  if (piece.length > 1) out.add(TrackLine(piece, colors[step], casing: casing, width: _runWidth));
  return out;
}

/// A whole day, runs coloured and lifts as quiet grey lines, or [only] one run.
List<TrackLine> dayTrack(DayTrack day, ColorSteps steps, {required bool dark, int? only}) {
  final colors = dark ? SkiColors.dark : SkiColors.light;
  final points = day.points;
  return [
    for (final s in day.segments)
      if (only == null && s.kind == SegmentKind.lift)
        TrackLine(
          [
            for (var i = s.startIndex; i <= s.endIndex; i += 5) points[i].geo,
            points[s.endIndex].geo,
          ],
          colors.lift,
          casing: colors.surface,
          width: _liftWidth,
        ),
    for (final (i, s) in day.segments.indexed)
      if (s.kind == SegmentKind.run && (only == null || only == i))
        ...coloredTrack(day.profile, steps, from: day.startOf(i), to: day.endOf(i), dark: dark),
  ];
}
