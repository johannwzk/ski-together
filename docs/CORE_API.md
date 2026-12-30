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

// ski_map.dart
enum PlaceKind { hut, restaurant, cafe, bar, toilets }
class SkiPlace { final String id; final PlaceKind kind; final GeoPoint point; final String? name; }
// SkiMap.places: List<SkiPlace>, empty in old cells and outside the Alps and Andorra

// lift_times.dart
class LiftRideEstimate { final int seconds; final bool fromMapData; final bool fromSamples; final int samples; }
LiftRideEstimate estimateLiftRide(Lift lift, {List<int> ownSeconds = const [], LiftTime? group});
({double fraction, DateTime topAt})? liftProgress(Lift lift, GeoPoint at, DateTime now, {required int rideSeconds});
bool ridesDown(Lift lift, GeoPoint at, Duration? since, {required int rideSeconds});   // since boarding; false when unknown

// forecast.dart
enum ForecastState { live, estimated, due, standing, unknown }
typedef LiftAhead = ({Lift lift, DateTime arrival});
class Forecast {
  final ForecastState state; final GeoPoint lastPoint; final Duration age;
  final GeoPoint point;                         // where they probably are now
  final Lift? lift; final Piste? piste;         // at most one
  final GeoPoint? end; final List<GeoPoint> ahead; final List<Lift> endLifts;
  final List<LiftAhead> liftsAhead;             // soonest first
  final DateTime? earliest, arrival, latest; final double? fraction;
}
Forecast forecast(LivePosition position, SkiMap map, DateTime now,
    {LiftRideEstimate Function(Lift)? liftRide, double? pace});
// Some microseconds, a few ms for the first call on a piste. Also runs as JavaScript.

// router.dart
class SkierProfile { final Difficulty maxDifficulty; final double speedFactor; }
class RouteLeg { final Lift? lift; final Piste? piste; final double seconds; final List<GeoPoint> line; }
class SkiRoute {
  final List<RouteLeg> legs; double get seconds;
  final Map<Difficulty, double> aboveLimitM;    // metres above maxDifficulty, hardest first
}
class SkiRouter {
  SkiRouter(SkiMap map, {int Function(Lift)? rideSeconds, double Function(Lift) waitSeconds = liftWaitSeconds});
  SkiRoute? route(GeoPoint from, GeoPoint to, SkierProfile skier, {String? onLiftId, bool down = false});
  // One search for many destinations: reach.secondsTo(place), reach.routeTo(place),
  // reach.outOfReach(place).
  RouteReach reachFrom(GeoPoint from, SkierProfile skier, {String? onLiftId, bool down = false});
}
enum OutOfReach { startOffMap, goalOffMap, notConnected }
double liftWaitSeconds(Lift lift);              // queue and gathering
// Building a router takes some 100 ms (use an isolate on the phone), a route a few ms.
// A leg without lift and piste is a walk.

// meet.dart
class MeetMember { final String id; final GeoPoint position; final SkierProfile profile; final String? onLiftId; final bool down; }
class MeetSuggestion {
  final String label; final GeoPoint place;
  final SkiPlace? hut;                                         // set: label is its name
  final Map<String, double> arrivalSeconds; final double waitSeconds;
  final Map<String, OutOfReach> leftOut;                       // by member id
  final Map<String, Map<Difficulty, double>> aboveLimitM;      // by member id, only who needs it
  final Set<String> needsLift;                                 // member ids; lifts may close late in the day
}
List<MeetSuggestion> suggestMeetings(SkiRouter router, SkiMap map, List<MeetMember> members, {int max = 3});
List<MeetSuggestion> nearestHuts(SkiRouter router, SkiMap map, List<MeetMember> members, {int max = 5});

// planner.dart
class RoutePlanner {
  RoutePlanner(SkiRouter router, SkierProfile skier);
  RouteStart? startNear(GeoPoint tap, {double maxM = 150});  // station or piste; any place will do
  RoutePlan begin(RouteStart start);
  List<RouteOption> options(RoutePlan plan);                 // what one can take next, nearest first
  RoutePlan? add(RoutePlan plan, String featureId, {GeoPoint? near});  // any lift or piste
  RoutePlan? fromStops(List<RouteStop> stops);
}
class RouteOption { final Lift? lift; final Piste? piste; final bool down; List<GeoPoint> get line; bool get leadsOn; }
class RoutePlan {                                            // never changes
  final RouteStart start; final List<RouteStep> steps; final RoutePlan? undo;
  int get liftCount; int get runCount; double secondsAt(double pace);
  Map<Difficulty, double> aboveLimitM(Difficulty limit); List<RouteStop> toStops({String startLabel});
}
class RouteStep {
  final Lift? lift; final Piste? piste; final bool down; String get label; GeoPoint get end;
  final List<RoutePart> way, ride; List<RoutePart> get filledIn; bool get leadsOn; double secondsAt(double pace);
}

// route_progress.dart
class RouteTrack {
  RouteTrack(RoutePlan plan);                                // measured from the start, in metres
  double get metres; double stepStartM(int step); double stepEndM(int step); int stepAt(double metres);
  GeoPoint placeAt(double metres); List<GeoPoint> lineFrom(double metres), lineUntil(double metres);
  RouteProgress locate(LivePosition position, {RouteProgress? last, DateTime? startAt});
}
class RouteForecast {
  RouteForecast(RouteTrack track, {required double pace, required DateTime now, RouteProgress? progress, DateTime? startAt});
  int get step; bool get isDone; DateTime startOf(int step); DateTime endOf(int step); DateTime get end;
}
GroupOnRoute? groupOnRoute(RouteTrack track, Iterable<RouteMember> members, DateTime now, {String? leaderId});
CatchUp? catchUp(RouteTrack track, RouteReach me, DateTime now, {RouteForecast? group, double fromM = 0});

// pace.dart
typedef RunPace = ({double seconds, double relaxedSeconds});
List<RunPace> measureRuns(List<Segment> segments, List<TrackPoint> points, SkiMap map);
double learnPace(Iterable<RunPace> runs);       // minPace 0.5 to maxPace 2, 1 with few runs
```

## Huts

`SkiMap.places` has the huts, restaurants, cafés, bars and toilets beside the pistes; names may be
missing. `suggestMeetings` prefers a named one to a lift station or crossing nearby, so the screens
work unchanged and may show an icon when `hut` is set. `nearestHuts` answers "where can we take a
break?", for one person or a group, nearest first and with the arrival times. Opening hours are not
known, so do not promise that a place is open.

On the map, draw `places` from zoom 13 with an icon per kind, and keep the base map's `poi` layer
(`huts` in `map_style.dart`) only where `places` is empty: it shows whole villages, starts at zoom 14
and lacks toilets, but works outside the Alps and Andorra.

## Search

```dart
enum FindKind { hut, toilets, lift, piste }
class MapSearch {
  MapSearch(SkiMap map, {List<String> Function(Find)? words});
  List<Find> find(String query, {FindKind? kind, GeoPoint? near, int max = 40});
}
```

Finds lifts, pistes and places by name or number, on the phone alone. Umlauts and accents may be
left out, small typos are forgiven, and `words` adds what the reader sees beside a name ("Hut").
A `Find` holds the lift, the place or all sections of the piste, and the lines to show on the map.
Keep the `MapSearch`: building it takes a moment on a large map.

## Routes beyond the limit

`maxDifficulty` holds whenever there is a way within it. If there is none, for example for someone
who already stands on a harder piste, the route goes above the limit as little as possible and
`aboveLimitM` tells how much: `{intermediate: 300}` reads "includes 300 m of red". It is empty for
a route within the limit; crossing a harder piste (up to 25 m) is not mentioned.

People and places away from the pistes are joined to them on foot, up to 2 km and 200 m uphill.
Such long walks are used only when nothing else works. `route` returns null only when a place is
really out of reach, and `outOfReach` tells why: off the map, or not connected.

Meeting suggestions are for as many people as possible. Whoever cannot come is in `leftOut` with
the reason, and missing in `arrivalSeconds`. The list is empty when no two people can meet.

## Where a friend is now

`forecast` moves a friend along their lift or slope from the last position they sent. Call it as
often as the screen is drawn, always with the same `SkiMap` object: it keeps the joined slopes.

| State | Meaning | Say |
|---|---|---|
| `live` | at most 20 s old | "on 11" |
| `estimated` | moved along the line since | "probably here" |
| `due` | `arrival` is past, `point` is the end | "should have arrived by now" |
| `standing` | stood or rested at the last report, `point` is that place | "standing"; with `arrival` set: "if they go on soon" |
| `unknown` | off the pistes, no activity, standing for 3 minutes without news, or 10 minutes past `latest` | the last position and its age |

- **End.** A slope ends where its last piece of the same name or number ends, and goes on to a lift
  shortly below when there is nothing else to choose. Nobody is moved beyond the end.
- **Forks.** Nobody knows where a friend will turn off. `arrival` holds if they stay on the slope;
  `liftsAhead` has the time to each lift they can still reach, up to 600 m off the slope.
- **Which piste.** `Activity.featureId` is the longest piste of the run so far and may lie behind.
  `Forecast.piste` is the one they are on; prefer it to the name in the activity.
- **Speed.** The skiing times of the router, divided by the friend's pace. The speed of the moment
  counts for about the first half minute. Lifts take the ride time from `liftRide`, corrected by the
  speed and the time since boarding.
- **Stops.** Who was slower than 0.5 m/s is not moved. On a piste the arrival assumes a stop of 40 s,
  and then moves on with the clock; on a lift it assumes 30 s, then the ride goes on. A stop
  after the last position cannot be seen; short ones are part of the usual pace.
- **Range.** `earliest` to `latest` grows with the time left and is meant to hold about four times
  in five.

## Times

An estimate is skiing time divided by `speedFactor`, plus lift rides, plus `liftWaitSeconds` for
each lift: 4 minutes for chairlifts and gondolas (queue below, gathering above), 2 for drag lifts,
half a minute for carpets, 7 for cable cars and trains that run to a timetable. Lunch is not included.

The app learns the speed factor from its own recordings:

1. After `segmentTrack` it stores `measureRuns(segments, points, map)` with the session.
2. `learnPace` of the runs of the last sessions is the own `SkierProfile.speedFactor`. The median
   run decides; with fewer than three runs it is 1, and with little skiing it stays close to 1.
3. The same number goes out as `LivePosition.pace`, because every phone works out the arrival of
   all members. For others use `position.pace ?? 1`.

## Planned routes

A plan is a list of steps: lifts and pistes somebody has chosen, in order.

- **Pistes.** Choosing one means skiing it to its natural end, over all its pieces with the same
  name. Choosing something that branches off on the way shortens it. No tap is needed for junctions.
- **Gaps.** Short links and walks are filled in silently. `add` takes any lift or piste of the map
  and fills in the fastest way within the limit, or above it when there is no other. Whatever nobody
  asked for (lifts, more than 350 m of piste) is in `filledIn`, and `undo` removes it with its step.
- **Dead ends.** `leadsOn` is false when no lift can be reached from the end.
- **Saving and sharing.** `toStops` keeps where the route begins, then for each step its lift or piste
  and where it is left. `fromStops` finds the ways between them again, on every phone for its owner.

`RouteTrack.locate` follows a person. Give it each new position together with its own last answer.
Breaks and small detours change nothing, a skipped step is noticed when they are back on the route
further on, and laps of the same lift are told apart. Off the route `metres` stays and `offRouteM`
grows. `RouteForecast` turns that into clock times, which move on while somebody stands still.

`groupOnRoute` decides where "the group" is: most of those within 10 minutes of each other on the
route. Its position is that of the last of them, its pace that of the slowest. Who is away, 300 m
off the route or silent for 15 minutes does not count. `catchUp` finds the start or end of a coming
step where a stray member meets the group soonest without letting it wait for more than some minutes.

## Piste maps

A `Panorama` says where lifts and pistes are on a resort's painted piste map. Places on the picture
are measured in widths of it. `tool/piste_maps` makes these files; nobody places anything on a phone.

- **Placing.** `PanoramaPlacer.place` looks for a paired lift or piste within 40 m and goes the same part along its
  painted line. Elsewhere it guesses from the lines around, says how far off that may be (`errorWidths`)
  and answers null rather than show something doubtful. Pass the lift somebody is riding as `on`.
- **Lines.** `course` turns a line on the ground, such as a route, into pieces along the painted lines. Where it leaves
  them for a place that is not certain, or follows a lift or piste without a pair, there is a gap.
- **Taps.** `touch` gives the paired lifts and pistes near a place on the picture, the nearest first,
  each with the real place that is meant.
- **Another picture.** Positions belong to one file only. Compare its SHA-256 with `PanoramaSource.sha256` before
  showing any.
- **Another map.** A line whose length has changed in the map data since it was paired is left out.
