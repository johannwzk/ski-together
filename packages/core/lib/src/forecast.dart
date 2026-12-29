import 'dart:math' as math;

import 'geo.dart';
import 'lift_times.dart';
import 'matching.dart';
import 'network.dart';
import 'pace.dart';
import 'protocol.dart';
import 'ski_map.dart';
import 'spatial.dart';

enum ForecastState {
  /// The position is fresh; the forecast point is at most some seconds ahead of it.
  live,

  /// No news for a while, moved along the lift or piste since.
  estimated,

  /// Should have arrived at the end by now, [Forecast.arrival] is past.
  due,

  /// Standing or resting, shown where they were last. With [Forecast.arrival]
  /// when they stand on a piste, in case they go on after a short stop.
  standing,

  /// Nothing can be said beyond the last position.
  unknown,
}

/// A lift someone may take next, and when they would be at its bottom.
typedef LiftAhead = ({Lift lift, DateTime arrival});

/// Where a friend probably is now and when they reach the end of the lift or
/// slope they are on.
class Forecast {
  const Forecast._({
    required this.state,
    required this.lastPoint,
    required this.age,
    required this.point,
    this.lift,
    this.piste,
    this.end,
    this.ahead = const [],
    this.endLifts = const [],
    this.liftsAhead = const [],
    this.earliest,
    this.arrival,
    this.latest,
    this.fraction,
  });

  final ForecastState state;

  /// The last position the friend sent, and how old it is.
  final GeoPoint lastPoint;
  final Duration age;

  /// Where they probably are now: on the line of the lift or piste, or
  /// [lastPoint] when nothing better is known.
  final GeoPoint point;

  /// What they were on at [lastPoint]. At most one of the two is set.
  final Lift? lift;
  final Piste? piste;

  /// The station they get off at, or the bottom of the slope. A slope ends where
  /// its last piece of the same name ends or, when nothing but one lift comes
  /// shortly below, at that lift.
  final GeoPoint? end;

  /// The line from [point] to [end], empty when [end] is null.
  final List<GeoPoint> ahead;

  /// The lifts that start at [end], the one with the most height first.
  final List<Lift> endLifts;

  /// On a piste, all lifts they can still ski to without going far beyond
  /// [end], also by turning off before. The one they can reach first is first.
  final List<LiftAhead> liftsAhead;

  /// When they get to [end], most likely between [earliest] and [latest].
  final DateTime? earliest;
  final DateTime? arrival;
  final DateTime? latest;

  /// Part of the lift or slope done at [point], 0 to 1.
  final double? fraction;
}

/// Works out where someone at [position] is [now].
///
/// Never moves anyone beyond the end of their lift or slope, nor when they
/// rest, stand or are not on anything the [map] knows. [liftRide] gives the
/// ride times learned so far, by default the usual ones are used. [pace] is the
/// friend's pace if known better than from [LivePosition.pace].
///
/// The first call for a piste joins its pieces; after that a call takes some
/// microseconds, so it may run every second for a whole group.
Forecast forecast(
  LivePosition position,
  SkiMap map,
  DateTime now, {
  LiftRideEstimate Function(Lift lift)? liftRide,
  double? pace,
}) {
  final news = _News(position, now);
  final found = switch (position.activity?.kind) {
    ActivityKind.lift => _onLift(news, map, liftRide ?? estimateLiftRide),
    ActivityKind.run => _RunLines.of(map).at(position)?.forecast(news, pace ?? position.pace ?? 1),
    ActivityKind.rest when news.age <= _standingFor => news.still(ForecastState.standing),
    _ => null,
  };
  return found ?? news.still(ForecastState.unknown);
}

/// Senders report every ten seconds while moving.
const _freshFor = Duration(seconds: 20);

/// Someone standing reports once a minute; after three missing reports they may
/// be anywhere.
const _standingFor = Duration(minutes: 3);

/// So long after the latest arrival, "should be there" says nothing any more.
const _dueForS = 600;

const _standingSpeed = 0.5;

/// The last position and the time since.
class _News {
  _News(this.position, DateTime now)
    : age = now.isAfter(position.time) ? now.difference(position.time) : Duration.zero;

  final LivePosition position;
  final Duration age;

  double get passed => _seconds(age);
  bool get isStanding => (position.speed ?? 1) < _standingSpeed;

  Forecast still(ForecastState state) =>
      Forecast._(state: state, lastPoint: position.geo, age: age, point: position.geo);

  /// On the way along [ahead]. All times are seconds after the last position.
  Forecast moving({
    required List<GeoPoint> ahead,
    required double fraction,
    required List<Lift> endLifts,
    List<({Lift lift, double seconds})> liftsAhead = const [],
    required double earliest,
    required double arrival,
    required double latest,
    bool standing = false,
    Lift? lift,
    Piste? piste,
  }) {
    if (passed > latest + _dueForS) return still(ForecastState.unknown);
    final due = passed >= arrival;
    DateTime at(double seconds) =>
        position.time.add(Duration(milliseconds: (seconds * 1000).round()));
    return Forecast._(
      state: due
          ? ForecastState.due
          : standing
          ? ForecastState.standing
          : age <= _freshFor
          ? ForecastState.live
          : ForecastState.estimated,
      lastPoint: position.geo,
      age: age,
      point: ahead.first,
      lift: lift,
      piste: piste,
      end: ahead.last,
      ahead: ahead,
      endLifts: endLifts,
      liftsAhead: [for (final (:lift, :seconds) in liftsAhead) (lift: lift, arrival: at(seconds))]
        ..sort((a, b) => a.arrival.compareTo(b.arrival)),
      earliest: at(due ? earliest : math.max(earliest, passed)),
      arrival: at(arrival),
      latest: at(latest),
      fraction: fraction,
    );
  }
}

double _seconds(Duration d) => d.inMilliseconds / 1000;

GeoPoint _between(GeoPoint a, GeoPoint b, double t) => GeoPoint(
  a.lat + (b.lat - a.lat) * t,
  a.lon + (b.lon - a.lon) * t,
  a.ele == null || b.ele == null ? null : a.ele! + (b.ele! - a.ele!) * t,
);

/// Lifts whose bottom is a short, fairly level walk from [place], the one with
/// the most height first.
List<Lift> _liftsFrom(GeoPoint place, SkiMap map, {Lift? except}) {
  const walkM = 150.0, climbM = 10.0;
  bool isClose(Lift lift) =>
      lift.id != except?.id &&
      distanceM(place, lift.bottom) <= walkM &&
      (lift.bottom.ele ?? 0) - (place.ele ?? lift.bottom.ele ?? 0) <= climbM;
  return [
    for (final i in MapIndex.of(map).lifts.near(place, walkM))
      if (isClose(map.lifts[i])) map.lifts[i],
  ]..sort((a, b) => (b.verticalM ?? 0).compareTo(a.verticalM ?? 0));
}

// Lifts.

Forecast? _onLift(_News news, SkiMap map, LiftRideEstimate Function(Lift) rideOf) {
  // Lifts stop often, but not for long.
  const stopS = 30.0;
  final position = news.position, activity = position.activity!;
  final lift = map.liftById[activity.featureId] ?? nearestLift(position.geo, map);
  final place = lift == null ? null : projectOnLine(position.geo, lift.line);
  if (lift == null || place == null || place.lengthM <= 0 || place.distanceM > 80) return null;

  final estimate = rideOf(lift);
  final since = activity.since == null ? null : _seconds(position.time.difference(activity.since!));
  final down = lift.twoWay && _ridesDown(place.fraction, since, estimate.seconds);
  final start = down ? 1 - place.fraction : place.fraction;
  final ride = _rideSeconds(estimate, start, since, position.speed, place.lengthM);

  final wait = news.isStanding ? stopS : 0.0;
  final left = (1 - start) * ride;
  final done = math.min(1.0, start + math.max(0, news.passed - wait) / ride);
  final line = down ? lift.line.reversed.toList() : lift.line;
  final known = estimate.fromSamples;
  return news.moving(
    ahead: _lineFrom(line, done * place.lengthM),
    fraction: done,
    endLifts: _liftsFrom(line.last, map, except: lift),
    earliest: left * (known ? 0.9 : 0.75) - 5,
    arrival: wait + left,
    latest: wait + left * (known ? 1.1 : 1.25) + 30,
    lift: lift,
  );
}

/// The time since boarding tells the direction, except around the middle.
bool _ridesDown(double fraction, double? since, int ride) =>
    since != null && (since - (1 - fraction) * ride).abs() < 45 && since - fraction * ride > 90;

/// The usual ride time, corrected by what can be seen of this ride.
double _rideSeconds(
  LiftRideEstimate estimate,
  double fraction,
  double? since,
  double? speed,
  double lengthM,
) {
  final usual = estimate.seconds.toDouble();
  // Past rides are better evidence than one moment.
  final trust = estimate.samples >= 3 ? 0.3 : 2.0;
  var sum = usual, weight = 1.0;
  void see(double seconds, double trust) {
    if (seconds < usual * 0.4 || seconds > usual * 2.5) return;
    sum += seconds * trust;
    weight += trust;
  }

  if (speed != null && speed >= _standingSpeed) see(lengthM / speed, trust);
  if (since != null && fraction > 0.15) see(since / fraction, trust * fraction);
  return math.max(1, sum / weight);
}

/// The part of [line] after the first [metres].
List<GeoPoint> _lineFrom(List<GeoPoint> line, double metres) {
  var rest = metres;
  for (var i = 0; i + 1 < line.length; i++) {
    final step = distanceM(line[i], line[i + 1]);
    if (rest < step) return [_between(line[i], line[i + 1], rest / step), ...line.skip(i + 1)];
    rest -= step;
  }
  return [line.last];
}

// Pistes.

/// A stretch of a piste.
typedef _Piece = ({List<GeoPoint> line, Piste piste});

/// A piste by its index in the map, from the place where someone gets on it.
typedef _Way = ({int piste, List<GeoPoint> line});

/// A way from a run to a lift: where to leave the run at the latest, and the
/// relaxed seconds from the start of the run to the lift.
typedef _Exit = ({Lift lift, double leaveM, double seconds});

/// The ways down from each piste, joined on first use and kept with the map.
class _RunLines {
  _RunLines(this.map);

  static final _cache = Expando<_RunLines>();
  static _RunLines of(SkiMap map) => _cache[map] ??= _RunLines(map);

  final SkiMap map;
  final _runs = <int, _RunLine>{};
  late final _index = {for (var i = 0; i < map.pistes.length; i++) map.pistes[i].id: i};
  late final _names = [for (final p in map.pistes) _namesOf(p)];

  /// Pieces closer than this belong together, OSM often leaves small gaps.
  static const _gapM = 60.0;

  /// How far below its end a run goes on when there is only one way to a lift.
  static const _tailM = 600.0;

  /// How far over other pistes a lift may lie to be listed as one of the next.
  /// People often ski on past the first lift.
  static const _detourM = 1500.0;

  /// "Zeiniseck, Waldabfahrt" 13, 11 is a stretch shared by two runs.
  static Set<String> _namesOf(Piste piste) => {
    for (final names in [piste.name, piste.ref])
      if (names != null)
        for (final name in names.split(RegExp('[,;]')))
          if (name.trim().isNotEmpty) name.trim().toLowerCase(),
  };

  _RunLine _runFrom(int piste) => _runs[piste] ??= _join(piste);

  /// The run someone is on, null off the pistes.
  _PlaceOnRun? at(LivePosition position) {
    final at = position.geo;
    // What phones report is the longest piste of the run so far, which may lie
    // behind already. So it only breaks ties.
    final reported = _index[position.activity?.featureId];
    final names = reported == null ? const <String>{} : _names[reported];

    int? best, area;
    var alongM = 0.0, bestScore = double.infinity;
    for (final i in MapIndex.of(map).pistes.near(at, _gapM)) {
      final piste = map.pistes[i];
      if (piste.isArea) {
        if ((area == null || i == reported) && insideRing(at, piste.line)) area = i;
        continue;
      }
      final place = projectOnLine(at, piste.line);
      if (place == null || place.distanceM > _gapM || place.lengthM <= 0) continue;
      final fits = i == reported || _names[i].any(names.contains);
      final isPast = place.alongM >= place.lengthM - 1;
      final score =
          place.distanceM + (fits ? 0 : 15) + (_names[i].isEmpty ? 10 : 0) + (isPast ? 20 : 0);
      if (score < bestScore) {
        best = i;
        alongM = place.alongM;
        bestScore = score;
      }
    }
    if (best != null) return _PlaceOnRun(_runFrom(best), map.pistes[best], alongM);
    return area == null ? null : _inArea(area, at);
  }

  /// Inside a piste drawn as an area without a line close by: straight down to
  /// its lowest place, unless that would leave the area.
  _PlaceOnRun? _inArea(int area, GeoPoint at) {
    final piste = map.pistes[area];
    final below = _runFrom(area);
    final bottom = below.points.first;
    if (bottom.ele == null) return null;
    final metres = distanceM(at, bottom);
    for (var d = _RunLine.stepM; d < metres - _RunLine.stepM; d += _RunLine.stepM) {
      if (!insideRing(_between(at, bottom, d / metres), piste.line)) return null;
    }
    final run = _RunLine(map, [
      (line: [GeoPoint(at.lat, at.lon, at.ele), bottom], piste: piste),
      ...below.pieces,
    ]);
    final startM = run.metres.last - below.metres.last;
    for (final e in below.exits) {
      run.exits.add((
        lift: e.lift,
        leaveM: startM + e.leaveM,
        seconds: run.secondsAt(startM) + e.seconds,
      ));
    }
    return _PlaceOnRun(run, piste, 0);
  }

  _RunLine _join(int start) {
    final piste = map.pistes[start];
    double height(GeoPoint p) => p.ele ?? double.infinity;
    final pieces = <_Piece>[
      (
        line: piste.isArea
            ? [piste.line.reduce((a, b) => height(b) < height(a) ? b : a)]
            : piste.line,
        piste: piste,
      ),
    ];
    final used = {start};

    // Follow the name. Where runs part, only the names of the branch count on.
    var names = _names[start];
    int shared(_Way way) => _names[way.piste].where(names.contains).length;
    while (names.isNotEmpty) {
      _Way? next;
      for (final way in _waysFrom(pieces.last.line.last, used)) {
        if (shared(way) > (next == null ? 0 : shared(next))) next = way;
      }
      if (next == null) break;
      names = names.intersection(_names[next.piste]);
      used.add(next.piste);
      pieces.add((line: next.line, piste: map.pistes[next.piste]));
    }

    if (_liftsFrom(pieces.last.line.last, map).isEmpty) {
      final way = _onlyWayToLift(pieces.last.line.last, used);
      pieces.addAll(way);
    }
    final run = _RunLine(map, pieces, aboveM: piste.isArea ? 0 : _lengthAbove(start));
    return run..exits.addAll(_exitsOf(run, {start, ...used}));
  }

  /// Pistes that go on from [place], from there on.
  Iterable<_Way> _waysFrom(GeoPoint place, Set<int> used) sync* {
    for (final i in MapIndex.of(map).pistes.near(place, _gapM)) {
      final piste = map.pistes[i];
      if (piste.isArea || used.contains(i)) continue;
      final on = projectOnLine(place, piste.line);
      if (on == null || on.distanceM > _gapM || on.lengthM - on.alongM < 5) continue;
      if ((on.point.ele ?? 0) - (place.ele ?? on.point.ele ?? 0) > 8) continue;
      yield (piste: i, line: [on.point, ...piste.line.skip(on.segmentIndex + 1)]);
    }
  }

  /// What lies between the end of a run and the lift below, empty when people
  /// have a choice there.
  List<_Piece> _onlyWayToLift(GeoPoint end, Set<int> used) {
    var shortest = const <_Piece>[];
    String? liftId;
    for (final next in _waysFrom(end, used)) {
      final way = _toLift(next, used, _tailM);
      if (way == null) {
        // Stubs do not count as a choice.
        if (lineLengthM(next.line) > 150) return const [];
        continue;
      }
      final id = _liftsFrom(way.last.line.last, map).first.id;
      if (liftId != null && liftId != id) return const [];
      liftId = id;
      if (shortest.isEmpty || _lengthOf(way) < _lengthOf(shortest)) shortest = way;
    }
    return shortest;
  }

  /// The shortest way that starts with [first] and leads over pistes to a lift,
  /// at most [metres] long.
  List<_Piece>? _toLift(_Way first, Set<int> used, double metres) {
    var left = metres - lineLengthM(first.line);
    if (left < 0) return null;
    final piece = (line: first.line, piste: map.pistes[first.piste]);
    if (_liftsFrom(first.line.last, map).isNotEmpty) return [piece];
    List<_Piece>? best;
    final usedNow = {...used, first.piste};
    for (final next in _waysFrom(first.line.last, usedNow)) {
      final way = _toLift(next, usedNow, left);
      if (way == null) continue;
      best = way;
      left = _lengthOf(way);
    }
    return best == null ? null : [piece, ...best];
  }

  static double _lengthOf(List<_Piece> way) =>
      way.fold(0, (sum, piece) => sum + lineLengthM(piece.line));

  /// The lifts along [run] and those reached by turning off it.
  Iterable<_Exit> _exitsOf(_RunLine run, Set<int> used) sync* {
    // Lifts beside the run, by how close it gets to them.
    final beside = <String, (double, _Exit)>{};
    // Pistes may run side by side for a while: they part at the last touch.
    final turns = <int, (int, _Way)>{};
    for (var i = 0; i < run.points.length; i++) {
      for (final lift in _liftsFrom(run.points[i], map)) {
        final metres = distanceM(run.points[i], lift.bottom);
        final (closest, before) = beside[lift.id] ?? (double.infinity, null as _Exit?);
        final seconds = metres < closest ? run.seconds[i] : before!.seconds;
        final exit = (lift: lift, leaveM: run.metres[i], seconds: seconds);
        beside[lift.id] = (math.min(metres, closest), exit);
      }
      for (final way in _waysFrom(run.points[i], used)) {
        turns[way.piste] = (i, way);
      }
    }
    yield* beside.values.map((b) => b.$2);
    for (final (leave, way) in turns.values) {
      final pieces = _toLift(way, used, _detourM);
      if (pieces == null) continue;
      final branch = _RunLine(map, pieces);
      for (final lift in branch.lifts) {
        yield (
          lift: lift,
          leaveM: run.metres[leave],
          seconds: run.seconds[leave] + branch.seconds.last,
        );
      }
    }
  }

  /// Length of the pieces of the same name above [piste].
  double _lengthAbove(int piste) {
    final used = {piste};
    var names = _names[piste], top = map.pistes[piste].line.first, metres = 0.0;
    bool leadsHere(int i) {
      final line = map.pistes[i].line;
      return !map.pistes[i].isArea &&
          !used.contains(i) &&
          line.length > 1 &&
          distanceM(line.last, top) <= _gapM &&
          _names[i].any(names.contains);
    }

    while (true) {
      final above = MapIndex.of(map).pistes.near(top, _gapM).where(leadsHere).firstOrNull;
      if (above == null) return metres;
      used.add(above);
      names = names.intersection(_names[above]);
      top = map.pistes[above].line.first;
      metres += lineLengthM(map.pistes[above].line);
    }
  }
}

/// The way down to the end of a run, with the time a relaxed skier takes.
class _RunLine {
  _RunLine(SkiMap map, this.pieces, {this.aboveM = 0}) {
    for (final (:line, :piste) in pieces) {
      _add(line.first, piste);
      for (var i = 0; i + 1 < line.length; i++) {
        final steps = math.max(1, (distanceM(line[i], line[i + 1]) / stepM).ceil());
        for (var s = 1; s <= steps; s++) {
          _add(_between(line[i], line[i + 1], s / steps), piste);
        }
      }
    }
    _addTimes();
    lifts = _liftsFrom(points.last, map);
  }

  static const stepM = 20.0;

  final List<_Piece> pieces;

  /// Length of the run above the first piece.
  final double aboveM;

  /// Those at the end.
  late final List<Lift> lifts;
  final exits = <_Exit>[];

  final points = <GeoPoint>[];
  final _pistes = <Piste>[];

  /// Metres and relaxed seconds from the start to each of [points].
  final metres = <double>[];
  final seconds = <double>[0];

  void _add(GeoPoint p, Piste piste) {
    metres.add(points.isEmpty ? 0 : metres.last + distanceM(points.last, p));
    points.add(p);
    _pistes.add(piste);
  }

  void _addTimes() {
    for (var i = 1; i < points.length; i++) {
      // Slope over about 100 m, as single steps carry the elevation model's noise.
      final a = math.max(0, i - 3), b = math.min(points.length - 1, i + 2);
      final top = points[a].ele, bottom = points[b].ele;
      final slope = top == null || bottom == null
          ? 1.0
          : (top - bottom) / math.max(1, metres[b] - metres[a]);
      seconds.add(
        seconds.last + relaxedSkiSeconds(_pistes[i].difficulty, metres[i] - metres[i - 1], slope),
      );
    }
  }

  double secondsAt(double along) => _interpolate(metres, seconds, along);
  double metresAt(double relaxed) => _interpolate(seconds, metres, relaxed);

  /// The way from [along] to the end.
  List<GeoPoint> lineFrom(double along) {
    final i = _indexOf(metres, along);
    if (i + 1 >= points.length) return [points.last];
    final step = metres[i + 1] - metres[i];
    final t = step <= 0 ? 0.0 : ((along - metres[i]) / step).clamp(0.0, 1.0);
    return [_between(points[i], points[i + 1], t), ...points.skip(i + 1)];
  }

  static double _interpolate(List<double> from, List<double> to, double x) {
    final i = _indexOf(from, x);
    if (i + 1 >= from.length) return to.last;
    final step = from[i + 1] - from[i];
    return step <= 0 ? to[i] : to[i] + (to[i + 1] - to[i]) * ((x - from[i]) / step).clamp(0, 1);
  }

  /// Index of the last value not above [x].
  static int _indexOf(List<double> values, double x) {
    var low = 0, high = values.length - 1;
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      values[middle] <= x ? low = middle : high = middle - 1;
    }
    return low;
  }
}

class _PlaceOnRun {
  _PlaceOnRun(this.run, this.piste, this.alongM);

  final _RunLine run;
  final Piste piste;
  final double alongM;

  late final _start = run.secondsAt(alongM);
  late final _left = run.seconds.last - _start;

  Forecast? forecast(_News news, double pace) {
    final own = pace.clamp(minPace, maxPace).toDouble();
    if (news.isStanding) return news.age <= _standingFor ? _standing(news, own) : null;

    final trip = _Trip(own, _paceNow(news.position.speed, own));
    final at = run.metresAt(_start + trip.relaxedAfter(news.passed));
    final arrival = trip.secondsFor(_left);
    return news.moving(
      ahead: run.lineFrom(at),
      fraction: _fraction(at),
      endLifts: run.lifts,
      liftsAhead: _ahead(at, trip.secondsFor),
      earliest: arrival * 0.65,
      arrival: arrival,
      latest: arrival * 1.5 + 30,
      piste: piste,
    );
  }

  /// Nobody is moved on a guess, but the time to the end assumes a short stop.
  Forecast _standing(_News news, double own) {
    // Half of the stops on a piste are over by then.
    const stopS = 40.0;
    final setOff = math.max(stopS, news.passed);
    final left = _left / own;
    return news.moving(
      standing: true,
      ahead: [news.position.geo, ...run.lineFrom(alongM)],
      fraction: _fraction(alongM),
      endLifts: run.lifts,
      liftsAhead: _ahead(alongM, (relaxed) => setOff + relaxed / own),
      earliest: news.passed + left * 0.65,
      arrival: setOff + left,
      latest: setOff + left * 1.5 + 120,
      piste: piste,
    );
  }

  /// The fastest way still open to each lift.
  List<({Lift lift, double seconds})> _ahead(double at, double Function(double relaxed) time) {
    final fastest = <String, _Exit>{};
    for (final exit in run.exits) {
      if (exit.leaveM < at - _RunLine.stepM) continue;
      final other = fastest[exit.lift.id];
      if (other == null || exit.seconds < other.seconds) fastest[exit.lift.id] = exit;
    }
    return [
      for (final e in fastest.values)
        (lift: e.lift, seconds: time(math.max(0, e.seconds - _start))),
    ];
  }

  double _fraction(double along) {
    final length = run.aboveM + run.metres.last;
    return length <= 0 ? 1 : ((run.aboveM + along) / length).clamp(0.0, 1.0);
  }

  /// The pace right now, judged by the current [speed] on this stretch.
  double _paceNow(double? speed, double own) {
    // Turns make the way skied longer than the line of the piste.
    const straight = 0.8, aheadM = 60.0;
    final metres = math.min(aheadM, run.metres.last - alongM);
    if (speed == null || metres < 5) return own;
    final relaxed = run.secondsAt(alongM + metres) - _start;
    return (speed * straight * relaxed / metres).clamp(0.3 * own, 3 * own);
  }
}

/// Skiing that starts at the pace of the moment and drifts to the usual one,
/// which contains the short stops people make.
class _Trip {
  _Trip(this.usual, this.current);

  final double usual;
  final double current;

  /// How long the pace of the moment lasts.
  static const _lastsS = 30.0;

  /// Relaxed seconds of way made in [seconds].
  double relaxedAfter(double seconds) =>
      usual * seconds + (current - usual) * _lastsS * (1 - math.exp(-seconds / _lastsS));

  /// The inverse of [relaxedAfter], which always grows.
  double secondsFor(double relaxed) {
    var low = 0.0, high = relaxed / math.min(usual, current);
    for (var i = 0; i < 24; i++) {
      final middle = (low + high) / 2;
      relaxedAfter(middle) < relaxed ? low = middle : high = middle;
    }
    return high;
  }
}
