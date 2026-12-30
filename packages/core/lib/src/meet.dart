import 'dart:math' as math;

import 'geo.dart';
import 'lift_times.dart';
import 'router.dart';
import 'ski_map.dart';

/// Someone who wants to meet the others.
class MeetMember {
  const MeetMember({
    required this.id,
    required this.position,
    this.profile = const SkierProfile(),
    this.onLiftId,
    this.down = false,
  });

  final String id;
  final GeoPoint position;
  final SkierProfile profile;

  /// The lift this person is riding, if any.
  final String? onLiftId;

  /// Whether they ride it down, see [ridesDown].
  final bool down;
}

class MeetSuggestion {
  const MeetSuggestion({
    required this.label,
    required this.place,
    required this.arrivalSeconds,
    required this.waitSeconds,
    this.hut,
    this.leftOut = const {},
    this.aboveLimitM = const {},
    this.ungroomed = const {},
    this.needsLift = const {},
  });

  /// For example "Bottom of Versingbahn", or the name of the [hut].
  final String label;
  final GeoPoint place;

  /// Set when the place is a hut, restaurant, café or bar.
  final SkiPlace? hut;

  /// Seconds from now until each member arrives, by member id. Without those
  /// who are [leftOut].
  final Map<String, double> arrivalSeconds;

  /// How long the first to arrive waits for the last.
  final double waitSeconds;

  /// Members who cannot get here at all, and why.
  final Map<String, OutOfReach> leftOut;

  /// Members whose way goes beyond their limit, see [SkiRoute.aboveLimitM].
  final Map<String, Map<Difficulty, double>> aboveLimitM;

  /// Those of them for whom [SkiRoute.skiRoutesUngroomed] holds.
  final Set<String> ungroomed;

  /// Members who still have to get on a lift, which may close before that late
  /// in the day.
  final Set<String> needsLift;
}

/// Places everyone can reach soon and at about the same time, best first and
/// clearly apart from each other.
///
/// Someone out of reach, say in another ski area, does not keep the others from
/// meeting: places are then for as many people as possible, and say who is
/// [MeetSuggestion.leftOut]. Empty when no two people can meet.
List<MeetSuggestion> suggestMeetings(
  SkiRouter router,
  SkiMap map,
  List<MeetMember> members, {
  int max = 3,
}) =>
    _suggest(router, members, _places(router, map).followedBy(_huts(map)), max: max, apartM: 300);

/// The huts, restaurants, cafés and bars that are best for these people, by the
/// same rules as [suggestMeetings]. Works for one person too.
List<MeetSuggestion> nearestHuts(
  SkiRouter router,
  SkiMap map,
  List<MeetMember> members, {
  int max = 5,
}) =>
    _suggest(router, members, _huts(map), max: max, apartM: 0);

List<MeetSuggestion> _suggest(
  SkiRouter router,
  List<MeetMember> members,
  Iterable<_Place> places, {
  required int max,
  required double apartM,
}) {
  if (members.isEmpty) return const [];
  final people = [
    for (final m in members)
      router.reachFrom(m.position, m.profile, onLiftId: m.onLiftId, down: m.down),
  ];

  // Sparing people a short stretch above their limit is worth about five minutes
  // more until all are there, however hard it is. Otherwise a few metres of ski
  // route would count like an hour. Each metre counts a second besides: nobody
  // skis kilometres of a piste that is too hard to save the others some minutes.
  const mostForHardship = 10 * 60.0;
  double tooHard(Iterable<RouteArrival> there) =>
      math.min(mostForHardship, there.fold(0.0, (sum, a) => sum + a.hardship)) +
      there.fold(0.0, (sum, a) => sum + a.aboveLimitM);

  var most = math.min(2, members.length);
  final scored = <({double score, _Place place, List<RouteArrival?> arrivals})>[];
  for (final place in places) {
    final arrivals = router.arrivals(people, place.place);
    final there = arrivals.nonNulls;
    if (there.length < most) continue;
    if (there.length > most) scored.clear();
    most = there.length;
    final seconds = there.map((a) => a.seconds);
    final last = seconds.reduce(math.max), wait = last - seconds.reduce(math.min);
    final mean = seconds.reduce((a, b) => a + b) / most;
    scored.add((
      // Some waiting is fine. Counted in full, it would send the first ones on
      // a detour that nobody gains from.
      score: last + 0.5 * wait + 0.5 * mean + place.handicap + tooHard(there),
      place: place,
      arrivals: arrivals,
    ));
  }
  scored.sort((a, b) => a.score.compareTo(b.score));

  const muchWorse = 20 * 60;
  final chosen = <MeetSuggestion>[];
  for (final (:score, :place, :arrivals) in scored) {
    if (chosen.length >= max || score > scored.first.score + muchWorse) break;
    if (chosen.every((c) => c.label != place.label && distanceM(c.place, place.place) >= apartM)) {
      chosen.add(_suggestion(members, people, place, arrivals));
    }
  }
  return chosen;
}

MeetSuggestion _suggestion(List<MeetMember> members, List<RouteReach> people, _Place place,
    List<RouteArrival?> arrivals) {
  final seconds = <String, double>{};
  final leftOut = <String, OutOfReach>{};
  final aboveLimitM = <String, Map<Difficulty, double>>{};
  final ungroomed = <String>{}, needsLift = <String>{};
  for (final (i, member) in members.indexed) {
    final arrival = arrivals[i];
    if (arrival == null) {
      leftOut[member.id] = people[i].outOfReach(place.place)!;
      continue;
    }
    seconds[member.id] = arrival.seconds;
    final way = people[i].routeTo(place.place)!;
    if (way.aboveLimitM.isNotEmpty) aboveLimitM[member.id] = way.aboveLimitM;
    if (way.skiRoutesUngroomed) ungroomed.add(member.id);
    if (way.needsLift(onLiftId: member.onLiftId)) needsLift.add(member.id);
  }
  return MeetSuggestion(
    label: place.label,
    place: place.place,
    hut: place.hut,
    arrivalSeconds: seconds,
    waitSeconds: seconds.values.reduce(math.max) - seconds.values.reduce(math.min),
    leftOut: leftOut,
    aboveLimitM: aboveLimitM,
    ungroomed: ungroomed,
    needsLift: needsLift,
  );
}

typedef _Place = ({String label, GeoPoint place, double handicap, SkiPlace? hut});

/// Places with a name. The handicap, in seconds, favours those that are easy to
/// find and good to stand at. Nobody would arrange to meet halfway down a piste
/// or at a practice lift unless it saves the others minutes.
Iterable<_Place> _places(SkiRouter router, SkiMap map) sync* {
  for (final lift in map.lifts) {
    final name = lift.name ?? lift.ref;
    if (name == null) continue;
    final small = switch (lift.type) {
      LiftType.magicCarpet ||
      LiftType.ropeTow ||
      LiftType.platter ||
      LiftType.tBar ||
      LiftType.jBar ||
      LiftType.dragLift =>
        120.0,
      _ => 0.0,
    };
    yield (label: 'Bottom of $name', place: lift.bottom, handicap: small, hut: null);
    yield (label: 'Top of $name', place: lift.top, handicap: small, hut: null);
  }
  String nameOf(Piste p) {
    final name = p.name ?? p.ref!;
    return name.startsWith(RegExp(r'\d')) ? 'piste $name' : name;
  }

  for (final j in router.junctions) {
    yield (
      label: 'Where ${nameOf(j.a)} meets ${nameOf(j.b)}',
      place: j.place,
      handicap: 300,
      hut: null,
    );
  }
}

/// Waiting is nicer inside, so a hut may take a little longer than the lift
/// station beside it.
Iterable<_Place> _huts(SkiMap map) sync* {
  for (final hut in map.places) {
    final name = hut.name;
    if (name == null || hut.kind == PlaceKind.toilets) continue;
    yield (label: name, place: hut.point, handicap: -90, hut: hut);
  }
}
