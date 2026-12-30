import 'dart:ui';

import 'package:ski_core/ski_core.dart';

import '../map/map_scene.dart';
import '../theme/colors.dart';

const _ink = SkiColors.onGo;
const _behind = Color(0xFF8798A5);

/// A route on the map: signal yellow ahead of [fromM], grey behind.
List<TrackLine> routeLines(RouteTrack track, double fromM) => [
  if (fromM > 0) TrackLine(_rounded(track.lineUntil(fromM)), _behind, casing: _ink, width: 0.9),
  if (fromM < track.metres) routeLine(track.lineFrom(fromM)),
];

TrackLine routeLine(List<GeoPoint> points) =>
    TrackLine(_rounded(points), SkiColors.go, casing: _ink, width: 1.4);

/// Bends like the pistes below. Where lifts and pistes meet a point comes twice;
/// there the corner stays.
List<GeoPoint> _rounded(List<GeoPoint> points) {
  final out = <GeoPoint>[];
  var from = 0;
  for (var i = 1; i <= points.length; i++) {
    if (i < points.length && distanceM(points[i - 1], points[i]) > 0.5) continue;
    out.addAll(roundedLine(points.sublist(from, i)).points);
    from = i;
  }
  return out;
}
