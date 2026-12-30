import 'package:ski_core/ski_core.dart';

import '../format.dart';
import '../strings.dart';
import '../together/meet_title.dart';

/// Where a route can go: whatever was tapped, held or looked for on the map.
class RouteGoal {
  const RouteGoal(this.name, this.points);

  RouteGoal.place(SkiPlace place)
    : name = placeTitle(place),
      points = [MapPoint(place.point, label: placeTitle(place, texts: sentTexts))];

  /// Up a lift, whichever part of it was tapped.
  RouteGoal.lift(Lift lift) : name = liftTitle(lift), points = [MapPoint.lift(lift, atTop: true)];

  /// Down a piste to exactly the point that was tapped.
  RouteGoal.pisteAt(Piste piste, GeoPoint at)
    : name = pisteTitle(piste),
      points = [MapPoint.piste(piste, at)];

  /// To where a piste called [name] starts, which is mapped in [sections].
  RouteGoal.pisteStart(this.name, List<Piste> sections) : points = _starts(sections);

  RouteGoal.junction(Junction junction)
    : name = S.junction(junction.label),
      points = [MapPoint(junction.at, label: sentTexts.junction(junction.label))];

  /// Any other place. [label] is the name that is sent, see [meetTitle].
  RouteGoal.spot(GeoPoint at, String label)
    : name = meetTitle(label),
      points = [MapPoint(at, label: label)];

  /// In my language.
  final String name;

  /// Any of these will do.
  final List<MapPoint> points;

  /// [plan] with the quickest way to here, null when there is none.
  RoutePlan? addTo(RoutePlan plan, RoutePlanner planner) {
    final pace = planner.skier.speedFactor;
    RoutePlan? best;
    for (final point in points) {
      final found = planner.addPoint(plan, point);
      if (found == null) continue;
      if (best == null || found.secondsAt(pace) < best.secondsAt(pace)) best = found;
    }
    return best;
  }

  /// Beginnings that no other section leads to.
  static List<MapPoint> _starts(List<Piste> sections) {
    final all = [
      for (final s in sections) MapPoint.piste(s, s.isArea ? _highest(s.line) : s.line.first),
    ];
    final heads = [
      for (final (i, start) in all.indexed)
        if (!sections.indexed.any(
          (o) => o.$1 != i && !o.$2.isArea && distanceM(o.$2.line.last, start.at) < 40,
        ))
          start,
    ];
    return heads.isEmpty ? all : heads;
  }

  static GeoPoint _highest(List<GeoPoint> line) =>
      line.reduce((a, b) => (b.ele ?? 0) > (a.ele ?? 0) ? b : a);
}
