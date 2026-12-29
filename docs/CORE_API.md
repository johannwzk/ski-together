# Core API agreed before implementation

Implemented in `packages/core/lib/src/`, exported from `ski_core.dart`. Signatures may gain
optional parameters; anything else is agreed with the users of the function first.

```dart
// gpx.dart
class GpxTrack { final String? name; final List<TrackPoint> points; }
List<GpxTrack> parseGpx(String xml);           // throws FormatException
String writeGpx(String name, List<TrackPoint> points);   // GPX 1.1, speed in an extension

// segmentation.dart
List<Segment> segmentTrack(List<TrackPoint> points, {SkiMap? map});
class LiveSegmenter {                           // same rules, one point at a time
  LiveSegmenter({SkiMap? map});
  set map(SkiMap? map);
  void add(TrackPoint p);
  List<Segment> get segments;                   // finished ones plus the current one
  ActivityKind get activity;                    // reacts within ~20-30 s
  Segment? get current;
}

// stats.dart
TrackStats computeStats(List<TrackPoint> points, List<Segment> segments);
double? robustMaxSpeed(List<TrackPoint> points);          // m/s, no GPS spikes
class ChartPoint { final double distanceM; final Duration elapsed; final double? ele; final double? speed; }
List<ChartPoint> chartSeries(List<TrackPoint> points, {int maxPoints = 600});
class FastestStretch { final double lengthM; final double speed; final int startIndex; final int endIndex; }
FastestStretch? fastestStretch(List<TrackPoint> points, double lengthM);  // "Fast Ride"

// steepness.dart  (degrees; percent = tan * 100)
double? liveSlopeDeg(List<TrackPoint> recent);            // positive downhill
class SlopeProfile { final double avgDeg; final double maxDeg; final List<double> stepsDeg; final double stepM; }
SlopeProfile? pisteSlope(Piste piste);
({double? avg, double? max}) trackSlope(List<TrackPoint> run);

// matching.dart
Lift? matchLift(List<TrackPoint> ride, SkiMap map);
List<Piste> matchPistes(List<TrackPoint> run, SkiMap map);  // in order, short touches dropped
Piste? nearestPiste(GeoPoint p, SkiMap map, {double maxM = 40, double? headingDeg});
Lift? nearestLift(GeoPoint p, SkiMap map, {double maxM = 40});
SkiArea? areaOf(List<TrackPoint> points, SkiMap map);

// map_data.dart
const double mapCellDeg = 0.1;                            // cell size
String mapCellKey(double lat, double lon);
List<String> mapCellsAround(GeoPoint p, {double radiusM = 12000});
Map<String, Object?> encodeSkiMap(SkiMap map);  SkiMap decodeSkiMap(Map<String, Object?> json);
SkiMap mergeSkiMaps(Iterable<SkiMap> maps);               // removes duplicates by id

// lift_times.dart
class LiftRideEstimate { final int seconds; final bool fromMapData; final bool fromSamples; final int samples; }
LiftRideEstimate estimateLiftRide(Lift lift, {List<int> ownSeconds = const [], LiftTime? group});
({double fraction, DateTime topAt})? liftProgress(Lift lift, GeoPoint at, DateTime now, {required int rideSeconds});

// router.dart
class SkierProfile { final Difficulty maxDifficulty; final double speedFactor; }
class RouteLeg { final Lift? lift; final Piste? piste; final double seconds; final List<GeoPoint> line; }
class SkiRoute { final List<RouteLeg> legs; double get seconds; }
class SkiRouter {
  SkiRouter(SkiMap map, {int Function(Lift)? rideSeconds});
  SkiRoute? route(GeoPoint from, GeoPoint to, SkierProfile skier, {String? onLiftId});
  // One search for many destinations: reach.secondsTo(place), reach.routeTo(place).
  RouteReach reachFrom(GeoPoint from, SkierProfile skier, {String? onLiftId});
}
// Building a router takes some 100 ms (use an isolate on the phone), a route a few ms.
// A leg without lift and piste is a walk. No route: null, also for someone who stands
// on a piste harder than their own maxDifficulty.

// meet.dart
class MeetMember { final String id; final GeoPoint position; final SkierProfile profile; final String? onLiftId; }
class MeetSuggestion { final String label; final GeoPoint place; final Map<String, double> arrivalSeconds; final double waitSeconds; }
List<MeetSuggestion> suggestMeetings(SkiRouter router, SkiMap map, List<MeetMember> members, {int max = 3});
```
