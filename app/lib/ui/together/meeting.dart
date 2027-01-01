import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import 'friend_status.dart';
import 'my_place.dart';

/// Who gets to a place when, by member id.
typedef PlaceTimes = ({
  /// Null for who cannot get there.
  Map<String, double?> seconds,
  Map<String, OutOfReach> leftOut,

  /// Who has to take a lift.
  Set<String> needsLift,
});

/// Everybody who takes part in the search for a meeting place, with all it
/// takes to work out ways in the background.
class Meeting {
  Meeting._(this._map, this._rides, this._members, this._me);

  final SkiMap _map;
  final Map<String, int> _rides;
  final List<MeetMember> _members;
  final String _me;

  /// Tests cannot wait for another isolate.
  @visibleForTesting
  static bool inBackground = true;

  /// People with an old or hidden position are left out: any time for them
  /// would be made up. So is who sits out, unless [withAway] asks for them.
  ///
  /// The phone found [me] itself at [foundAt], see [MyPlace]; null when it was recorded.
  factory Meeting.of(
    AppServices services,
    GeoPoint? me, {
    bool withAway = false,
    DateTime? foundAt,
  }) {
    final mapData = services.mapData;
    final map = mapData.view.value.map;
    final view = services.group.view.value;
    final settings = services.settings.settings.value;
    final live = services.recorder.live.value;
    String? liftOf(Activity? a) => a?.kind == ActivityKind.lift ? a!.featureId : null;
    bool ridingDown(Activity? a, GeoPoint at, DateTime? time) {
      final lift = map.liftById[liftOf(a)];
      final since = a?.since;
      return lift != null &&
          (a!.down ||
              ridesDown(
                lift,
                at,
                since == null ? null : time?.difference(since),
                rideSeconds: mapData.liftEstimate(lift).seconds,
              ));
    }

    // Without GPS the recorder does not notice that I have left the lift.
    var riding = live.activity;
    if (me != null && foundAt != null) {
      final line = map.liftById[liftOf(riding)]?.line;
      final away = line == null ? null : projectOnLine(me, line)?.distanceM;
      if (away != null && away > _besideLiftM) {
        riding = const Activity(kind: ActivityKind.unknown);
      }
    }

    return Meeting._(
      map,
      {for (final l in map.lifts) l.id: mapData.liftEstimate(l).seconds},
      [
        if (me != null && (withAway || !(view.me?.away ?? false)))
          MeetMember(
            id: view.myId ?? '',
            position: me,
            profile: SkierProfile(
              maxDifficulty: settings.maxDifficulty,
              speedFactor: services.sessions.pace,
            ),
            onLiftId: liftOf(riding),
            down: ridingDown(riding, me, foundAt ?? live.last?.time),
          ),
        for (final m in view.others)
          if (m.position case final p? when !m.paused && !isOld(p) && (withAway || !m.away))
            MeetMember(
              id: m.id,
              position: p.geo,
              profile: SkierProfile(maxDifficulty: m.maxDifficulty, speedFactor: p.pace ?? 1),
              onLiftId: liftOf(p.activity),
              down: ridingDown(p.activity, p.geo, p.time),
            ),
      ],
      view.myId ?? '',
    );
  }

  static const _besideLiftM = 150;

  bool includes(String id) => _members.any((m) => m.id == id);

  /// The same search with some of the people.
  Meeting only(Set<String> ids) => Meeting._(_map, _rides, [
    for (final m in _members)
      if (ids.contains(m.id)) m,
  ], _me);

  /// The best places, or with [huts] only those with something to eat or drink.
  Future<List<MeetSuggestion>> suggestions({bool huts = false}) =>
      _run(huts ? _suggestHuts : _suggest, this);

  Future<PlaceTimes> arrivals(GeoPoint place) => _run(_arrive, (this, place));

  /// Seconds for me to each of [places]; null where I cannot get. Nothing
  /// while my position is unknown.
  Future<Map<GeoPoint, double?>> myTimes(List<GeoPoint> places) =>
      _run(_reach, (only({_me}), places));

  static Future<R> _run<Q, R>(R Function(Q) work, Q input) =>
      inBackground ? compute(work, input) : SynchronousFuture(work(input));

  SkiRouter _router() =>
      SkiRouter(_map, rideSeconds: (l) => _rides[l.id] ?? estimateLiftRide(l).seconds);
}

List<MeetSuggestion> _suggest(Meeting m) => suggestMeetings(m._router(), m._map, m._members);

List<MeetSuggestion> _suggestHuts(Meeting m) => nearestHuts(m._router(), m._map, m._members);

PlaceTimes _arrive((Meeting, GeoPoint) input) {
  final (m, place) = input;
  final router = m._router();
  final PlaceTimes times = (seconds: {}, leftOut: {}, needsLift: {});
  for (final p in m._members) {
    final reach = router.reachFrom(p.position, p.profile, onLiftId: p.onLiftId, down: p.down);
    times.seconds[p.id] = reach.secondsTo(place);
    if (reach.outOfReach(place) case final why?) times.leftOut[p.id] = why;
    if (reach.routeTo(place)?.needsLift(onLiftId: p.onLiftId) ?? false) times.needsLift.add(p.id);
  }
  return times;
}

Map<GeoPoint, double?> _reach((Meeting, List<GeoPoint>) input) {
  final (m, places) = input;
  if (m._members.isEmpty) return const {};
  final MeetMember(:position, :profile, :onLiftId, :down) = m._members.single;
  final reach = m._router().reachFrom(position, profile, onLiftId: onLiftId, down: down);
  return {for (final p in places) p: reach.secondsTo(p)};
}

/// A name people understand: a hut, a station, else a piste, else null.
String? placeName(
  SkiMap map,
  GeoPoint at,
  String Function(Piste) pisteTitle, {
  required String Function(String) top,
  required String Function(String) bottom,
}) {
  for (final p in map.places) {
    if (p.name != null && distanceM(at, p.point) < 40) return p.name;
  }
  String? name;
  var best = 130.0;
  for (final l in map.lifts) {
    if (l.name == null) continue;
    for (final (end, label) in [(l.top, top), (l.bottom, bottom)]) {
      final d = distanceM(at, end);
      if (d < best) (name, best) = (label(l.name!), d);
    }
  }
  if (name != null) return name;
  final piste = nearestPiste(at, map, maxM: 80);
  return piste == null ? null : pisteTitle(piste);
}
