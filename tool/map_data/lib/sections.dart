import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';

/// Shares out the ride time where the sections of one gondola all have the time
/// for the whole way.
///
/// Two sections of the same time in a row can also be a coincidence. What counts
/// is which reading is closer to the usual speed.
List<Lift> shareRideTimes(List<Lift> gondolas) {
  final byTime = <int, List<Lift>>{};
  for (final lift in gondolas) {
    if (lift.durationS case final time?) (byTime[time] ??= []).add(lift);
  }
  final shared = <Lift, int>{};
  byTime.forEach((time, same) {
    for (final chain in _chains(same)) {
      final usual = chain.map(_usualSeconds).toList();
      final whole = usual.reduce((a, b) => a + b);
      // The geometric middle between the time once and once for each section.
      if (time * math.sqrt(chain.length) <= whole) continue;
      for (final (i, lift) in chain.indexed) {
        shared[lift] = (time * usual[i] / whole).round();
      }
    }
  });
  return [for (final lift in gondolas) _withTime(lift, shared[lift] ?? lift.durationS)];
}

/// Lifts that each start where the one before ends, two or more.
Iterable<List<Lift>> _chains(List<Lift> lifts) sync* {
  const changeM = 150;
  Lift? after(Lift lift) => lifts
      .where((l) => l != lift && distanceM(lift.top, l.bottom) < changeM)
      .firstOrNull;
  final next = {for (final lift in lifts) lift: after(lift)};
  final seen = <Lift>{};
  for (final first in lifts.toSet().difference(next.values.nonNulls.toSet())) {
    final chain = <Lift>[];
    for (Lift? lift = first; lift != null && seen.add(lift); lift = next[lift]) {
      chain.add(lift);
    }
    if (chain.length > 1) yield chain;
  }
}

int _usualSeconds(Lift lift) => estimateLiftRide(_withTime(lift, null)).seconds;

Lift _withTime(Lift lift, int? seconds) => Lift(
  id: lift.id,
  type: lift.type,
  line: lift.line,
  name: lift.name,
  ref: lift.ref,
  durationS: seconds,
  capacityPerHour: lift.capacityPerHour,
  occupancy: lift.occupancy,
  twoWay: lift.twoWay,
  areaIds: lift.areaIds,
);
