import 'package:ski_core/ski_core.dart';

import 'database.dart';

/// Rides from the bottom to the top of a known lift. Only these say something
/// about how long the lift takes; getting on or off halfway does not count.
List<LiftRide> completeLiftRides(List<Segment> segments, List<TrackPoint> points, SkiMap map) {
  final rides = <LiftRide>[];
  for (final s in segments) {
    final lift = map.liftById[s.featureId];
    if (s.kind != SegmentKind.lift || lift == null || lift.line.length < 2) continue;
    final from = projectOnLine(points[s.startIndex].geo, lift.line);
    final to = projectOnLine(points[s.endIndex].geo, lift.line);
    if (from == null || to == null) continue;
    if (from.fraction > 0.1 || to.fraction < 0.9) continue;
    rides.add(LiftRide(liftId: lift.id, start: s.start, seconds: s.duration.inSeconds));
  }
  return rides;
}
