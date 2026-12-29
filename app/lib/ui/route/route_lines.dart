import 'dart:ui';

import 'package:ski_core/ski_core.dart';

import '../map/map_scene.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';

const _ink = SkiColors.onGo;
const _behind = Color(0xFF8798A5);

/// A route on the map: signal yellow ahead of [fromM], grey behind.
List<TrackLine> routeLines(RouteTrack track, double fromM) => [
  if (fromM > 0) TrackLine(track.lineUntil(fromM), _behind, casing: _ink, width: 0.9),
  if (fromM < track.metres) routeLine(track.lineFrom(fromM)),
];

TrackLine routeLine(List<GeoPoint> points) =>
    TrackLine(points, SkiColors.go, casing: _ink, width: 1.4);

Color optionColor(RouteOption option, {required bool dark}) => switch (option.piste) {
  null => dark ? const Color(0xFFF2F6F8) : _ink,
  final piste => difficultyColor(piste.difficulty, dark: dark),
};

/// A plan so far, and the lifts and pistes that can follow, in their own colours
/// with a yellow rim.
List<TrackLine> planLines(RoutePlan plan, List<RouteOption> options, {required bool dark}) => [
  if (plan.steps.isNotEmpty) routeLine([for (final part in plan.parts) ...part.line]),
  for (final option in options)
    if (!option.down)
      TrackLine(option.line, optionColor(option, dark: dark), casing: SkiColors.go, width: 2.2),
];
