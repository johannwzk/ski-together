import 'dart:math' as math;

import 'geo.dart';
import 'pace.dart';
import 'planner.dart';
import 'protocol.dart';
import 'router.dart';

/// A planned route measured from its start, to find people on it and to tell
/// when they are where. Build it once per [plan].
class RouteTrack {
  RouteTrack(this.plan) {
    var metres = 0.0;
    for (final (i, step) in plan.steps.indexed) {
      _stepStartM.add(metres);
      for (final part in step.parts) {
        if (part.line.isEmpty) continue;
        final from = metres, first = _points.length;
        for (final point in part.line) {
          if (_points.length > first) metres += distanceM(_points.last, point);
          _points.add(point);
          _metres.add(metres);
        }
        _pieces.add((part: part, step: i, fromM: from, toM: metres, first: first));
      }
      _stepEndM.add(metres);
    }
  }

  final RoutePlan plan;
  final _pieces = <({RoutePart part, int step, double fromM, double toM, int first})>[];
  final _points = <GeoPoint>[];
  final _metres = <double>[];
  final _stepStartM = <double>[];
  final _stepEndM = <double>[];

  double get metres => _metres.last;

  double stepStartM(int step) => _stepStartM[step];
  double stepEndM(int step) => _stepEndM[step];

  /// The step at [metres]. Between two, the later one.
  int stepAt(double metres) {
    var step = 0;
    while (step + 1 < _stepStartM.length && _stepStartM[step + 1] <= metres + 1) {
      step++;
    }
    return step;
  }

  /// Seconds from the start until someone with [pace] is at [metres]. At the
  /// bottom of a lift the queue is still ahead.
  double secondsTo(double metres, double pace) {
    var seconds = 0.0;
    for (final piece in _pieces) {
      if (metres <= piece.fromM) break;
      final part = piece.part, length = piece.toM - piece.fromM;
      final done = length <= 0 ? 1.0 : math.min(1.0, (metres - piece.fromM) / length);
      seconds += part.waitSeconds + (part.secondsAt(pace) - part.waitSeconds) * done;
    }
    return seconds;
  }

  /// The queue someone at [metres] stands in, null elsewhere.
  ({double fromM, double seconds})? _queueAt(double metres) {
    for (final piece in _pieces) {
      final ahead = piece.fromM - metres;
      if (piece.part.waitSeconds > 0 && ahead < 60 && ahead > -30) {
        return (fromM: piece.fromM, seconds: piece.part.waitSeconds);
      }
    }
    return null;
  }

  GeoPoint placeAt(double metres) {
    final i = _metres.indexWhere((m) => m >= metres);
    if (i <= 0) return i < 0 ? _points.last : _points.first;
    final a = _points[i - 1], b = _points[i], step = _metres[i] - _metres[i - 1];
    final t = step <= 0 ? 1.0 : (metres - _metres[i - 1]) / step;
    return GeoPoint(a.lat + (b.lat - a.lat) * t, a.lon + (b.lon - a.lon) * t);
  }

  /// The part of the route still ahead.
  List<GeoPoint> lineFrom(double metres) =>
      [placeAt(metres), ..._points.skip(_metres.indexWhere((m) => m > metres).clamp(0, _points.length))];

  /// The way from the start to [metres].
  List<GeoPoint> lineUntil(double metres) =>
      [..._points.take(_metres.where((m) => m < metres).length), placeAt(metres)];

  static const _nearM = 70.0;

  /// Follows someone along the route. [last] is what this returned for the
  /// position before, null for the first one. Until they are on the route,
  /// [startAt], when it began, helps to tell the laps of a repeated lift apart,
  /// and those on their way from those who are there by chance.
  ///
  /// Small detours and breaks change nothing. Whoever skips a step is found
  /// again further on.
  RouteProgress locate(LivePosition position, {RouteProgress? last, DateTime? startAt}) {
    if (last != null && !position.time.isAfter(last.seenAt)) return last;
    final pace = position.pace ?? 1;
    final here = _candidates(position);
    final from = last ?? RouteProgress._(metres: 0, seenAt: position.time, arrivedAt: position.time);

    if (last == null || !last.hasStarted) return _begin(position, here, from, startAt);

    // How far one may have come since. Lifts and pistes are hardly ever left,
    // so a jump to another lap needs a reason.
    final passed = _secondsBetween(last.onRouteAt, position.time);
    final expected = _metresAt(secondsTo(last.metres, pace) + passed, pace) - last.metres;
    double effort((double, double) c) {
      final ahead = c.$1 - last.metres;
      return c.$2 +
          (ahead < 0
              ? -ahead * 0.5
              : ahead > expected
                  ? (ahead - expected) * 0.1
                  : (expected - ahead) * 0.02);
    }

    final likely = here.where((c) {
      final ahead = c.$1 - last.metres;
      return ahead > -250 && ahead < 300 + 15 * passed;
    });
    final best = _least(likely, effort);
    if (best != null) return from._at(this, best.$1, position);

    // Somewhere else on the route: believed once it lasts.
    final other = _least(here, effort);
    if (other != null) {
      final since = last._elsewhereSince ?? position.time;
      if (_secondsBetween(since, position.time) >= 90) return from._at(this, other.$1, position);
      return from._off(position, other.$2, elsewhereSince: since);
    }
    return from._off(position, _distance(position.geo, last.metres));
  }

  /// Someone's first place on the route.
  ///
  /// Who happens to ski on a later piste when the route begins is not on the way
  /// yet. They count once the others can be there too, or once they have come
  /// along a whole step in the order of the route.
  RouteProgress _begin(
      LivePosition position, List<(double, double)> here, RouteProgress from, DateTime? startAt) {
    final pace = position.pace ?? 1;
    final expected =
        startAt == null ? 0.0 : math.max(0.0, _secondsBetween(startAt, position.time));
    double early((double, double) c) => secondsTo(c.$1, pace) - expected;
    // People are late more often than early.
    double lateness((double, double) c) => c.$2 + (early(c) > 0 ? early(c) * 2 : -early(c));

    // The longer they are under way, the further they may be ahead of the plan.
    final limit = startAt == null ? double.infinity : _earlySeconds + expected / 2;
    final best = _least(here.where((c) => stepAt(c.$1) == 0 || early(c) <= limit), lateness);
    if (best != null) return from._at(this, best.$1, position);

    var guess = from._guess;
    if (guess case (:final progress, :final step)) {
      final next = locate(position, last: progress), nextStep = stepAt(next.metres);
      final off = next.offSince;
      if (off != null && _secondsBetween(off, position.time) > 5 * 60) {
        guess = null;
      } else if (nextStep > stepAt(progress.metres) + 1) {
        // Skipped some, so the guess was wrong.
        guess = (progress: next, step: nextStep);
      } else if (next.isOnRoute && nextStep > step + 1) {
        return from._at(this, next.metres, position);
      } else {
        guess = (progress: next, step: step);
      }
    }
    if (guess == null) {
      if (_least(here, lateness) case final place?) {
        guess = (progress: from._at(this, place.$1, position), step: stepAt(place.$1));
      }
    }
    return from._off(position, _distance(position.geo, 0), guess: guess);
  }

  static const _earlySeconds = 5 * 60;

  /// Places on the route close to [position], as metres along it and off it.
  List<(double, double)> _candidates(LivePosition position) {
    final kind = position.activity?.kind;
    final liftId = kind == ActivityKind.lift ? position.activity?.featureId : null;
    final found = <(double, double)>[];
    (double, double)? best;
    void close() {
      if (best case final candidate?) found.add(candidate);
      best = null;
    }

    for (final piece in _pieces) {
      final lift = piece.part.lift;
      // Pistes often run right below a lift.
      if (lift != null) close();
      if (liftId != null ? lift?.id != liftId : lift != null && kind == ActivityKind.run) {
        close();
        continue;
      }
      for (var i = 0; i + 1 < piece.part.line.length; i++) {
        final at = piece.first + i;
        final near = projectOnLine(position.geo, _points.sublist(at, at + 2))!;
        if (near.distanceM > _nearM) {
          close();
        } else if (near.distanceM < (best?.$2 ?? double.infinity)) {
          best = (_metres[at] + near.fraction * (_metres[at + 1] - _metres[at]), near.distanceM);
        }
      }
      if (lift != null) close();
    }
    close();
    return found;
  }

  double _metresAt(double seconds, double pace) {
    var left = seconds;
    for (final piece in _pieces) {
      final whole = piece.part.secondsAt(pace);
      if (left < whole) {
        final moving = whole - piece.part.waitSeconds;
        final done = moving <= 0 ? 0.0 : math.max(0.0, left - piece.part.waitSeconds) / moving;
        return piece.fromM + done * (piece.toM - piece.fromM);
      }
      left -= whole;
    }
    return metres;
  }

  /// Metres from [place] to the route after [fromM].
  double _distance(GeoPoint place, double fromM) {
    final ahead = lineFrom(fromM);
    return ahead.length < 2
        ? distanceM(place, ahead.first)
        : projectOnLine(place, ahead)?.distanceM ?? distanceM(place, ahead.first);
  }
}

T? _least<T>(Iterable<T> all, double Function(T) of) {
  T? best;
  var least = double.infinity;
  for (final one in all) {
    final value = of(one);
    if (value < least) (best, least) = (one, value);
  }
  return best;
}

double _secondsBetween(DateTime from, DateTime to) => to.difference(from).inMilliseconds / 1000;
DateTime _after(DateTime from, double seconds) =>
    from.add(Duration(milliseconds: (seconds * 1000).round()));

/// How far someone has come on a route, see [RouteTrack.locate].
class RouteProgress {
  const RouteProgress._({
    required this.metres,
    required this.seenAt,
    required this.arrivedAt,
    this._onRouteAt,
    this.offRouteM = 0,
    this.offSince,
    this.hasStarted = false,
    this.isDone = false,
    this._elsewhereSince,
    this._guess,
  });

  /// Along the route. Keeps its value while someone is off the route.
  final double metres;

  /// Time of the last position.
  final DateTime seenAt;

  /// Since when they are about here, for example in a queue.
  final DateTime arrivedAt;

  /// Metres to the coming part of the route, 0 on it.
  final double offRouteM;
  final DateTime? offSince;

  /// Whether they have been on the route at all.
  final bool hasStarted;
  final bool isDone;
  final DateTime? _onRouteAt;
  final DateTime? _elsewhereSince;

  /// Where they would be, had they begun at that step of all places.
  final ({RouteProgress progress, int step})? _guess;

  bool get isOnRoute => offSince == null;

  /// When they were last seen on the route.
  DateTime get onRouteAt => _onRouteAt ?? seenAt;

  RouteProgress _at(RouteTrack track, double metres, LivePosition position) {
    final stays = hasStarted && isOnRoute && (metres - this.metres).abs() < 30;
    return RouteProgress._(
      // Standing people drift a little, which is no way made.
      metres: stays ? math.max(metres, this.metres) : metres,
      seenAt: position.time,
      arrivedAt: stays && (position.speed ?? 0) < 1 ? arrivedAt : position.time,
      onRouteAt: position.time,
      hasStarted: true,
      isDone: metres > track.metres - 80,
    );
  }

  RouteProgress _off(LivePosition position, double metresOff,
          {DateTime? elsewhereSince, ({RouteProgress progress, int step})? guess}) =>
      RouteProgress._(
        metres: metres,
        seenAt: position.time,
        arrivedAt: arrivedAt,
        onRouteAt: onRouteAt,
        offRouteM: metresOff,
        offSince: offSince ?? position.time,
        hasStarted: hasStarted,
        // The end is the end, wherever one goes for lunch.
        isDone: isDone,
        elsewhereSince: elsewhereSince,
        guess: guess,
      );
}

/// When someone, or a whole group, gets where on a route.
class RouteForecast {
  RouteForecast(this.track, {required this.pace, required this.now, this.progress, this.startAt});

  final RouteTrack track;
  final double pace;
  final DateTime now;

  /// Null when nobody is on the way yet.
  final RouteProgress? progress;

  /// When the route is meant to begin.
  final DateTime? startAt;

  double get metres => progress?.metres ?? 0;

  /// The step they are on, or the first one.
  late final int step = track.stepAt(metres);
  bool get isDone => progress?.isDone ?? false;

  bool get _isWaitingForStart =>
      metres < 150 && startAt != null && startAt!.isAfter(now) && !isDone;

  late final double _done = () {
    final at = progress, queue = track._queueAt(metres);
    if (at == null || queue == null || _isWaitingForStart) return track.secondsTo(metres, pace);
    final queued = _secondsBetween(at.arrivedAt, at.seenAt);
    return track.secondsTo(math.min(metres, queue.fromM), pace) + math.min(queued, queue.seconds);
  }();

  late final DateTime _from = _isWaitingForStart ? startAt! : progress?.seenAt ?? now;

  /// When they are at [metres], never before [now].
  DateTime timeAt(double metres) {
    final time = _after(_from, track.secondsTo(metres, pace) - _done);
    return time.isBefore(now) ? now : time;
  }

  DateTime startOf(int step) => timeAt(track.stepStartM(step));
  DateTime endOf(int step) => timeAt(track.stepEndM(step));
  DateTime get end => timeAt(track.metres);
}

/// Someone of a group with a shared route.
class RouteMember {
  const RouteMember(this.id, this.progress, {this.pace = 1, this.away = false});

  final String id;
  final RouteProgress progress;
  final double pace;

  /// Sits out, see [Member.away].
  final bool away;
}

/// The part of a group that travels together along a route.
class GroupOnRoute {
  const GroupOnRoute(this.memberIds, this.progress, this.pace);

  final Set<String> memberIds;

  /// Of the last of them, as the others wait at the next lift.
  final RouteProgress progress;

  /// Of the slowest.
  final double pace;
}

/// Where "the group" is: most of the people on the route who are close to each
/// other. Those who sit out, have strayed off, or have not been heard of for a
/// while do not count. When two halves are equally big, the one of [leaderId]
/// or else the one further ahead. Null when nobody is on the route.
GroupOnRoute? groupOnRoute(RouteTrack track, Iterable<RouteMember> members, DateTime now,
    {String? leaderId}) {
  const farOffM = 300, togetherSeconds = 10 * 60;
  final there = [
    for (final m in members)
      if (!m.away &&
          m.progress.hasStarted &&
          m.progress.offRouteM <= farOffM &&
          now.difference(m.progress.seenAt) <= const Duration(minutes: 15))
        (member: m, seconds: track.secondsTo(m.progress.metres, 1)),
  ]..sort((a, b) => a.seconds.compareTo(b.seconds));
  if (there.isEmpty) return null;

  final clusters = [
    [there.first],
  ];
  for (final next in there.skip(1)) {
    next.seconds - clusters.last.last.seconds > togetherSeconds
        ? clusters.add([next])
        : clusters.last.add(next);
  }
  var best = clusters.last;
  bool hasLeader(List<({RouteMember member, double seconds})> c) =>
      c.any((m) => m.member.id == leaderId);
  for (final cluster in clusters.reversed.skip(1)) {
    final more = cluster.length - best.length;
    if (more > 0 || (more == 0 && hasLeader(cluster) && !hasLeader(best))) best = cluster;
  }
  return GroupOnRoute(
    {for (final m in best) m.member.id},
    best.first.member.progress,
    best.map((m) => m.member.pace).reduce(math.min).clamp(minPace, maxPace),
  );
}

/// Where and when a stray member gets back to the route.
class CatchUp {
  const CatchUp(
      {required this.step,
      required this.atEnd,
      required this.place,
      required this.way,
      required this.arrival,
      this.groupArrival});

  /// The step of the route at whose start or end they join.
  final int step;
  final bool atEnd;
  final GeoPoint place;

  /// From here to there. May go beyond the limit, see [SkiRoute.aboveLimitM].
  final SkiRoute way;
  final DateTime arrival;

  /// When the group is there, null when there is none to catch.
  final DateTime? groupArrival;
}

/// The place on the coming route where someone can join the group soonest without
/// letting it wait for long. Without a [group], where to get back on the route
/// from [me]. Null only when nothing of the route can be reached.
CatchUp? catchUp(RouteTrack track, RouteReach me, DateTime now,
    {RouteForecast? group, double fromM = 0}) {
  const patience = 3 * 60;
  final from = group?.metres ?? fromM;
  // Repeated lifts have the same stations.
  final arrivals = <GeoPoint, RouteArrival?>{};
  final places = [
    for (final (i, step) in track.plan.steps.indexed)
      for (final atEnd in const [false, true])
        (
          step: i,
          atEnd: atEnd,
          place: atEnd ? step.end : step.ride.first.line.first,
          metres: atEnd ? track.stepEndM(i) : track.stepStartM(i),
        ),
  ];

  final best = _least(places.where((p) => p.metres >= from || p == places.last), (p) {
    final arrival = arrivals.putIfAbsent(p.place, () => me.arrivalAt(p.place));
    if (arrival == null) return double.infinity;
    var cost = arrival.seconds + 30 * arrival.hardship;
    // Lift stations are easy to find.
    if (track.plan.steps[p.step].lift == null) cost += 60;
    if (group == null) {
      // Rather not skip half of the route.
      return cost + 0.5 * (track.secondsTo(p.metres, 1) - track.secondsTo(from, 1));
    }
    final wait = arrival.seconds - _secondsBetween(now, group.timeAt(p.metres));
    cost += math.max(0, -wait);
    // At the very end nobody waits.
    return p == places.last ? cost : cost + 3 * math.max(0, wait - patience);
  });
  if (best == null) return null;
  return CatchUp(
    step: best.step,
    atEnd: best.atEnd,
    place: best.place,
    way: me.routeTo(best.place)!,
    arrival: _after(now, arrivals[best.place]!.seconds),
    groupArrival: group?.timeAt(best.metres),
  );
}
