import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';

/// Sums over several days.
class Totals {
  Totals(this.days);

  /// Newest first.
  final List<SessionSummary> days;

  double _sum(double Function(TrackStats) value) => days.fold(0, (sum, d) => sum + value(d.stats));

  late final double skiDistanceM = _sum((s) => s.skiDistanceM);
  late final double descentM = _sum((s) => s.descentM);
  late final double maxSpeed = days.fold(0, (best, d) => math.max(best, d.stats.maxSpeed ?? 0));
  late final double mostDescentM = days.fold(0, (most, d) => math.max(most, d.stats.descentM));
  late final int runCount = days.fold(0, (sum, d) => sum + d.stats.runCount);
  late final Duration skiTime = days.fold(Duration.zero, (sum, d) => sum + d.stats.skiTime);

  /// Two recordings on one date are one ski day.
  late final int dayCount = {
    for (final d in days) (d.start.toLocal().year, d.start.toLocal().month, d.start.toLocal().day),
  }.length;
}

/// A season is named after the year it starts in and runs from September on.
int seasonOf(DateTime t) {
  final l = t.toLocal();
  return l.month >= DateTime.september ? l.year : l.year - 1;
}

/// Days grouped by [key], both newest first.
Map<K, List<SessionSummary>> groupDays<K>(Iterable<SessionSummary> days, K Function(DateTime) key) {
  final sorted = days.toList()..sort((a, b) => b.start.compareTo(a.start));
  final out = <K, List<SessionSummary>>{};
  for (final d in sorted) {
    out.putIfAbsent(key(d.start), () => []).add(d);
  }
  return out;
}
