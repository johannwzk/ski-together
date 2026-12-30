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
  ColorScale scale, {
  required double from,
  required double to,
  required bool dark,
}) {
  if (track.length < 2) return const [];
  final first = track.indexAt(from), last = track.indexAt(to);
  final values = identical(scale, speedScale) ? track.speeds : track.slopes;
  int shadeAt(int i) => scale.shadeOf(values[i].isNaN ? 0 : values[i]);
  final casing = dark ? const Color(0xFF0B1217) : SkiColors.light.ink;
  final out = <TrackLine>[];
  var piece = [track.geo(first)];
  var shade = shadeAt(first);
  void add() => out.add(
    TrackLine(
      piece,
      scale.shade(shade, dark: dark),
      casing: casing,
      width: _runWidth,
    ),
  );
  for (var i = first + 1; i <= last; i++) {
    final at = track.geo(i);
    if (distanceM(piece.last, at) > 4 || i == last) piece.add(at);
    // Very short pieces only flicker.
    final now = shadeAt(i);
    if (now != shade && piece.length > 3) {
      add();
      piece = [piece.last];
      shade = now;
    }
  }
  if (piece.length > 1) add();
  return out;
}

/// A stretch in colour on the rest of the day, which is only grey.
List<TrackLine> stretchTrack(
  DayTrack day, {
  required double from,
  required double to,
  required bool dark,
}) {
  final colors = dark ? SkiColors.dark : SkiColors.light;
  final track = day.profile;
  return [
    for (final (i, s) in day.segments.indexed)
      if (s.kind != SegmentKind.rest)
        TrackLine(
          [
            for (var p = track.indexAt(day.startOf(i)); p < track.indexAt(day.endOf(i)); p += 3)
              track.geo(p),
            track.at(day.endOf(i)).geo,
          ],
          colors.rest,
          casing: colors.surface,
          width: _liftWidth,
        ),
    ...coloredTrack(track, speedScale, from: from, to: to, dark: dark),
  ];
}

/// A whole day, runs coloured and lifts as quiet grey lines, or [only] one run.
/// Without a [scale] all runs have the same colour.
List<TrackLine> dayTrack(DayTrack day, ColorScale? scale, {required bool dark, int? only}) {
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
        if (scale != null)
          ...coloredTrack(day.profile, scale, from: day.startOf(i), to: day.endOf(i), dark: dark)
        else
          TrackLine(
            [
              for (var i = s.startIndex; i <= s.endIndex; i += 2) points[i].geo,
              points[s.endIndex].geo,
            ],
            colors.run,
            casing: dark ? const Color(0xFF0B1217) : SkiColors.light.ink,
            width: _runWidth,
          ),
  ];
}
