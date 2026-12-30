import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';

/// A run and the day it belongs to.
class BestRun {
  const BestRun(this.day, this.index, this.run);

  final SessionSummary day;

  /// Its place in the segments of the day.
  final int index;
  final Segment run;
}

/// Everything about one piste in some days.
class PisteBest {
  PisteBest(this.piste, this.areaName);

  /// Any ride on it, for its name and colour.
  final PisteRide piste;
  final String? areaName;

  /// Runs that included it.
  int count = 0;

  /// m/s, and where that was.
  double maxSpeed = 0;
  BestRun? fastest;
}

/// The best of some days.
class Bests {
  /// [days] with their [segments] by id.
  factory Bests(List<SessionSummary> days, Map<String, List<Segment>> segments) {
    SessionSummary? most;
    BestRun? fastest, longest, steepest;
    final pistes = <(String?, String), PisteBest>{};
    BestRun? better(BestRun? best, BestRun run, double? Function(Segment) value) =>
        (value(run.run) ?? 0) > (best == null ? 0 : value(best.run)!) ? run : best;

    for (final day in days) {
      if (day.stats.descentM > (most?.stats.descentM ?? 0)) most = day;
      for (final (i, s) in (segments[day.id] ?? const <Segment>[]).indexed) {
        if (s.kind != SegmentKind.run) continue;
        final run = BestRun(day, i, s);
        fastest = better(fastest, run, (r) => r.maxSpeed);
        longest = better(longest, run, (r) => r.distanceM);
        steepest = better(steepest, run, (r) => r.maxSlopeDeg);
        final counted = <PisteBest>{};
        for (final ride in s.pistes) {
          final name = ride.ref ?? ride.name;
          if (name == null) continue;
          final piste = pistes[(day.areaName, name)] ??= PisteBest(ride, day.areaName);
          if (counted.add(piste)) piste.count++;
          if ((ride.maxSpeed ?? 0) > piste.maxSpeed) {
            piste
              ..maxSpeed = ride.maxSpeed!
              ..fastest = run;
          }
        }
      }
    }
    return Bests._(
      mostDescent: most,
      fastest: fastest,
      longest: longest,
      steepest: steepest,
      pistes: pistes.values.toList()..sort((a, b) => b.count.compareTo(a.count)),
    );
  }

  const Bests._({
    required this.mostDescent,
    required this.fastest,
    required this.longest,
    required this.steepest,
    required this.pistes,
  });

  final SessionSummary? mostDescent;
  final BestRun? fastest;
  final BestRun? longest;

  /// By its steepest stretch.
  final BestRun? steepest;

  /// Those skied most often first.
  final List<PisteBest> pistes;
}
