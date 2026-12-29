import 'dart:math' as math;

import 'geo.dart';
import 'router.dart';
import 'ski_map.dart';

/// Someone who wants to meet the others.
class MeetMember {
  const MeetMember({
    required this.id,
    required this.position,
    this.profile = const SkierProfile(),
    this.onLiftId,
  });

  final String id;
  final GeoPoint position;
  final SkierProfile profile;

  /// The lift this person is riding, if any.
  final String? onLiftId;
}

class MeetSuggestion {
  const MeetSuggestion({
    required this.label,
    required this.place,
    required this.arrivalSeconds,
    required this.waitSeconds,
  });

  /// For example "Bottom of Versingbahn".
  final String label;
  final GeoPoint place;

  /// Seconds from now until each member arrives, by member id.
  final Map<String, double> arrivalSeconds;

  /// How long the first to arrive waits for the last.
  final double waitSeconds;
}

/// Places everyone can reach soon and at about the same time, best first and
/// clearly apart from each other. Empty when there is no such place.
List<MeetSuggestion> suggestMeetings(
  SkiRouter router,
  SkiMap map,
  List<MeetMember> members, {
  int max = 3,
}) {
  if (members.isEmpty) return const [];
  final people = [
    for (final m in members) router.reachFrom(m.position, m.profile, onLiftId: m.onLiftId),
  ];

  final scored = <(double, MeetSuggestion)>[];
  for (final place in _places(router, map)) {
    final arrivals = router.arrivals(people, place.place);
    if (arrivals == null) continue;
    final last = arrivals.reduce(math.max), wait = last - arrivals.reduce(math.min);
    final mean = arrivals.reduce((a, b) => a + b) / arrivals.length;
    scored.add((
      last + wait + 0.2 * mean + place.handicap,
      MeetSuggestion(
        label: place.label,
        place: place.place,
        arrivalSeconds: {for (final (i, m) in members.indexed) m.id: arrivals[i]},
        waitSeconds: wait,
      ),
    ));
  }
  scored.sort((a, b) => a.$1.compareTo(b.$1));

  const apartM = 300.0, muchWorse = 20 * 60;
  final chosen = <MeetSuggestion>[];
  for (final (score, suggestion) in scored) {
    if (chosen.length >= max || score > scored.first.$1 + muchWorse) break;
    if (chosen.every((c) =>
        c.label != suggestion.label && distanceM(c.place, suggestion.place) >= apartM)) {
      chosen.add(suggestion);
    }
  }
  return chosen;
}

/// Places with a name. The handicap, in seconds, favours those that are easy to
/// find and good to stand at.
Iterable<({String label, GeoPoint place, double handicap})> _places(
    SkiRouter router, SkiMap map) sync* {
  for (final lift in map.lifts) {
    final name = lift.name ?? lift.ref;
    if (name == null) continue;
    final small = switch (lift.type) {
      LiftType.magicCarpet || LiftType.ropeTow => 90.0,
      _ => 0.0,
    };
    yield (label: 'Bottom of $name', place: lift.bottom, handicap: small);
    yield (label: 'Top of $name', place: lift.top, handicap: small);
  }
  String nameOf(Piste p) {
    final name = p.name ?? p.ref!;
    return name.startsWith(RegExp(r'\d')) ? 'piste $name' : name;
  }

  for (final j in router.junctions) {
    yield (label: 'Where ${nameOf(j.a)} meets ${nameOf(j.b)}', place: j.place, handicap: 60);
  }
}
