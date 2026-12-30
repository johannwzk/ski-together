import 'dart:math' as math;
import 'dart:typed_data';

import 'geo.dart';
import 'map_point.dart';
import 'network.dart';
import 'protocol.dart';
import 'queue.dart';
import 'router.dart';
import 'ski_map.dart';
import 'spatial.dart';

/// Where a route begins: at the station of [lift], on [piste], or just at [place].
class RouteStart {
  const RouteStart(this.place, {this.lift, this.atTop = false, this.piste});

  final GeoPoint place;
  final Lift? lift;

  /// Which station of [lift].
  final bool atTop;
  final Piste? piste;
}

/// A piece of a route as it is travelled: a lift ride, skiing on one piste or,
/// with neither, a few steps on foot.
class RoutePart {
  const RoutePart({
    required this.line,
    this.lift,
    this.piste,
    this.difficulty,
    this.waitSeconds = 0,
    this.fixedSeconds = 0,
    this.skiSeconds = 0,
  });

  final List<GeoPoint> line;
  final Lift? lift;
  final Piste? piste;

  /// Of [piste], guessed from its steepness when the map has none.
  final Difficulty? difficulty;

  /// Queueing below a lift and gathering above.
  final double waitSeconds;

  /// Riding or walking, the same for everyone.
  final double fixedSeconds;

  /// For a relaxed skier.
  final double skiSeconds;

  double secondsAt(double pace) => waitSeconds + fixedSeconds + skiSeconds / pace;

  RoutePart _with(RoutePart next) => RoutePart(
        line: [...line, ...next.line.skip(line.last == next.line.first ? 1 : 0)],
        lift: lift,
        piste: piste,
        difficulty: difficulty,
        waitSeconds: waitSeconds + next.waitSeconds,
        fixedSeconds: fixedSeconds + next.fixedSeconds,
        skiSeconds: skiSeconds + next.skiSeconds,
      );
}

/// One choice of the planning person: a lift to ride, a piste to ski or a place to
/// go to, together with whatever is needed to get there.
class RouteStep {
  RouteStep._(
      {this.lift,
      this.piste,
      this.down = false,
      this._placeLabel = '',
      required this.way,
      required this._ride});

  final Lift? lift;
  final Piste? piste;
  final String _placeLabel;

  /// Riding [lift] down.
  final bool down;

  /// The way from the step before, found by the router. Often empty or a few metres.
  final List<RoutePart> way;
  final _Ride _ride;

  /// The lift or piste itself, as far as it is used. For a place, the last metres
  /// on foot.
  late final List<RoutePart> ride = _ride.parts;

  Iterable<RoutePart> get parts => way.followedBy(ride);

  /// Null for a place.
  String? get featureId => lift?.id ?? piste?.id;

  /// Whether this leads to a hut, a junction or a pin rather than along something.
  bool get isPlace => lift == null && piste == null;

  /// What the signs call it, empty when unknown.
  String get label =>
      isPlace ? _placeLabel : lift?.name ?? lift?.ref ?? piste?.label ?? '';

  /// Metres on foot from the last lift or piste to a place beside it, through
  /// ground the map does not know. 0 when there are only a few.
  double get remainingM {
    final metres = isPlace ? lineLengthM(ride.last.line) : 0.0;
    return metres > 25 ? metres : 0;
  }

  GeoPoint get end => ride.last.line.last;

  /// False when no lift can be reached from the end: the day ends here.
  bool get leadsOn => _ride.leadsOn;

  /// Lifts and longer pieces of piste in [way], which nobody has asked for.
  late final List<RoutePart> filledIn = [
    for (final part in way)
      if (part.lift != null || (part.piste != null && lineLengthM(part.line) > 350)) part,
  ];

  double secondsAt(double pace) => parts.fold(0, (sum, part) => sum + part.secondsAt(pace));

  RouteStep _endingAt(_Exit exit) => _ride.stand != null || identical(exit, _ride.exits.last)
      ? this
      : _riding(_ride.until(exit));

  RouteStep _riding(_Ride ride) => RouteStep._(
      lift: lift, piste: piste, down: down, placeLabel: _placeLabel, way: way, ride: ride);
}

/// A route while it is put together. Plans never change: [RoutePlanner.add]
/// returns a new one, and [undo] leads back to the one before.
class RoutePlan {
  RoutePlan._(this.start, this.steps, this.undo, this._startStand);

  final RouteStart start;
  final List<RouteStep> steps;

  /// The plan before the last choice, null at the start.
  final RoutePlan? undo;
  final _Stand _startStand;

  /// Where one stands at the end, null when that is still open: a piste can be
  /// left anywhere on the way down.
  _Stand? get _stand => steps.isEmpty ? _startStand : steps.last._ride.stand;

  GeoPoint get _end => steps.isEmpty ? start.place : steps.last.end;

  Iterable<RoutePart> get parts => steps.expand((s) => s.parts);

  int get liftCount => parts.where((p) => p.lift != null).length;

  /// Descents: all skiing between two lifts is one run.
  int get runCount {
    var runs = 0;
    var skied = 0.0;
    for (final part in parts.followedBy(const [RoutePart(line: [], fixedSeconds: -1)])) {
      if (part.piste != null) skied += lineLengthM(part.line);
      if (part.lift != null || part.fixedSeconds < 0) {
        if (skied > 100) runs++;
        skied = 0;
      }
    }
    return runs;
  }

  double secondsAt(double pace) => steps.fold(0, (sum, step) => sum + step.secondsAt(pace));

  /// Metres on pistes harder than [limit], by difficulty, hardest first.
  Map<Difficulty, double> aboveLimitM(Difficulty limit) {
    final above = <Difficulty, double>{};
    for (final part in parts) {
      final difficulty = part.difficulty;
      if (difficulty == null || difficulty.index <= limit.index) continue;
      above[difficulty] = (above[difficulty] ?? 0) + lineLengthM(part.line);
    }
    final hardest = above.entries.where((e) => e.value > 25).toList()
      ..sort((a, b) => b.key.index.compareTo(a.key.index));
    return Map.fromEntries(hardest);
  }

  /// Whether the map says of all ski routes on it that they are not groomed, see
  /// [Piste.isUngroomed].
  bool get skiRoutesUngroomed => parts
      .where((part) => part.difficulty == Difficulty.freeride)
      .every((part) => part.piste!.isUngroomed);

  /// What is saved and shared: the start, then for each step its lift or piste,
  /// none for a place, and where one leaves it. See [RoutePlanner.fromStops].
  List<RouteStop> toStops({String startLabel = ''}) {
    double short(double degrees) => (degrees * 1e5).roundToDouble() / 1e5;
    RouteStop stop(GeoPoint at, String label, String? id) =>
        RouteStop(lat: short(at.lat), lon: short(at.lon), label: label, featureId: id);
    return [
      stop(start.place, startLabel, start.lift?.id ?? start.piste?.id),
      for (final step in steps) stop(step.end, step.label, step.featureId),
    ];
  }
}

/// A lift or piste one can take next.
class RouteOption {
  RouteOption._({this.lift, this.piste, this.down = false, required this._ride});

  final Lift? lift;
  final Piste? piste;

  /// Riding [lift] down.
  final bool down;
  final _Ride _ride;

  String get featureId => lift?.id ?? piste!.id;

  /// The whole ride, for a piste down to its natural end.
  late final List<GeoPoint> line = [for (final part in _ride.parts) ...part.line];

  /// See [RouteStep.leadsOn].
  bool get leadsOn => _ride.leadsOn;
}

/// Puts routes together lift by lift and piste by piste.
///
/// Choosing a piste means skiing it to its natural end. Choosing something that
/// branches off on the way simply shortens it. Whatever lies between two choices
/// is filled in with the fastest way within the skier's limit.
class RoutePlanner {
  RoutePlanner(SkiRouter router, this.skier)
      : _router = router,
        _net = router.network;

  final SkiRouter _router;
  final SkiNetwork _net;
  final SkierProfile skier;

  // How much better it is to keep skiing the chosen pistes: seconds that count
  // for each second skipped of the last piste and of the next one. The next one
  // counts more, so of several crossings the first is taken.
  static const _skippedLast = 0.25;
  static const _skippedNext = 0.3;

  // How far to look for the next step, in seconds. Skiing counts 2.5 times, so
  // that walking a few metres is better than skiing somewhere first.
  static const _liftGap = 300.0;
  static const _pisteGap = 120.0;

  /// The station or piste closest to a tap, null when there is none within [maxM].
  RouteStart? startNear(GeoPoint tap, {double maxM = 150}) {
    RouteStart? best;
    var bestM = maxM;
    for (var p = 0; p < _net.map.pistes.length; p++) {
      final piste = _net.map.pistes[p];
      if (piste.isArea) continue;
      final near = projectOnLine(tap, piste.line);
      if (near == null || near.distanceM >= bestM) continue;
      bestM = near.distanceM;
      best = RouteStart(near.point, piste: piste);
    }
    // Stations are smaller and more likely meant than the pistes around them.
    bestM = math.min(maxM, bestM + maxM / 2);
    for (final lift in _net.map.lifts) {
      for (final (place, atTop) in [(lift.bottom, false), (lift.top, true)]) {
        final metres = distanceM(tap, place);
        if (metres >= bestM) continue;
        bestM = metres;
        best = RouteStart(place, lift: lift, atTop: atTop);
      }
    }
    return best;
  }

  /// A plan without steps. Any place will do, it need not be on a piste.
  RoutePlan begin(RouteStart start) => RoutePlan._(start, const [], null, _standAt(start.place));

  /// [begin] at a place on the map.
  RoutePlan beginAt(MapPoint start) => begin(RouteStart(start.at,
      lift: start.kind == MapPointKind.station ? start.lift : null,
      atTop: start.atTop,
      piste: start.piste));

  static const _lastResort = 1e5;

  _Stand _standAt(GeoPoint place) {
    var accesses = _net.accessFrom(place);
    if (!accesses.any((a) => a.node != null && _net.leadsToLift[a.node!])) {
      accesses = [...accesses, ..._net.farAccesses(place, leaving: true)];
    }
    final valley = _net.valleyAccesses(place, leaving: true);
    return _Stand(place, accesses, [
      for (final access in [...accesses, ...valley])
        if (access.node case final node?)
          _Exit(node,
              seconds: 0,
              metres: 0,
              // Through unknown ground only when nothing else leads there, and all
              // through the village only when nothing else leads anywhere.
              extraCost: access.walkSeconds * (access.roughM > 0 ? 3 : 1) +
                  (valley.contains(access) ? _lastResort : 0) +
                  access.skiSeconds / skier.speedFactor,
              before: [
                ..._walking(place, access),
                if (access.piste >= 0 && access.skiSeconds > 0)
                  _skiing(access.piste, _net.accessLine(access, arriving: false), access.skiSeconds),
              ]),
    ]);
  }

  // On a piste, the closest sample may be 10 m away.
  List<RoutePart> _walking(GeoPoint from, NetAccess access) => [
        if (distanceM(from, access.place) > (access.piste >= 0 ? 12 : 5))
          RoutePart(line: [from, access.place], fixedSeconds: access.walkSeconds),
      ];

  /// Everything one can take from the end of the plan or on the way there.
  List<RouteOption> options(RoutePlan plan) {
    for (final reach in const [1.0, 4.0]) {
      final found = _options(plan, reach);
      if (found.isNotEmpty) return found;
    }
    return const [];
  }

  List<RouteOption> _options(RoutePlan plan, double reach) {
    final flood = _nearby(plan, reach);
    final last = plan.steps.lastOrNull;
    final found = <(double, RouteOption)>[];
    final pistes = <int>{};
    for (final node in flood.nodes) {
      if (node < 2 * _net.map.lifts.length) {
        final lift = _net.map.lifts[node >> 1];
        final down = node.isOdd;
        if (down && (!lift.twoWay || lift == last?.lift)) continue;
        // Hardly anybody rides down when there is snow.
        final cost = flood.costTo(node) + (down ? 1000 : 0);
        found.add((cost, RouteOption._(lift: lift, down: down, ride: _rideLift(node >> 1, down: down))));
      } else if (flood.gapTo(node) <= _pisteGap * reach) {
        pistes.add(_net.pisteOf(node)!);
      }
      pistes.addAll(_net.areasAt(node).where(_isBare));
    }
    for (final stretch in plan._stand == null ? last!._ride.stretches : const <_Stretch>[]) {
      pistes.remove(stretch.piste);
    }

    final skiing = <(double, RouteOption)>[];
    for (final p in pistes) {
      final entry = _entry(flood, p);
      if (entry == null) continue;
      final option = RouteOption._(piste: _net.map.pistes[p], ride: _follow(p, entry));
      skiing.add((flood.costTo(entry), option));
    }
    final useful = _useful([for (final (_, option) in skiing) option], last?.piste);
    found.addAll(skiing.where((s) => useful.contains(s.$2)));
    found.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final (_, option) in found) option];
  }

  /// [pistes] without the scraps every map has: links of a few metres, and more
  /// than one drawing of the same piste.
  Set<RouteOption> _useful(List<RouteOption> pistes, Piste? last) {
    bool isScrap(RouteOption option) {
      final names = _namesOf(option.piste!);
      final sameName = [
        for (final other in pistes)
          if (other != option && _namesOf(other.piste!).any(names.contains)) other,
      ];
      if (option.piste!.isArea) {
        return names.isEmpty
            ? pistes.any((other) => !other.piste!.isArea)
            : option._ride.metres < 100 ||
                sameName.any((other) => !other.piste!.isArea) ||
                (last != null && _namesOf(last).any(names.contains));
      }
      // A later piece of a piste that can be skied from further up.
      final first = option._ride.stretches.first.piste;
      if (sameName.any((o) => o._ride.stretches.skip(1).any((s) => s.piste == first))) return true;
      // Short links are filled in when somebody wants to go beyond.
      if (!option.leadsOn) return false;
      final metres = option._ride.metres;
      if (names.isEmpty) return metres < 300;
      final isNamesake = last != null && _namesOf(last).any(names.contains) ||
          sameName.any((other) => other._ride.metres > metres);
      return metres < (isNamesake ? 200 : 80);
    }

    return {
      for (final option in pistes)
        if (!isScrap(option)) option,
    };
  }

  /// Where several pistes share the snow, the map lists the names of all.
  static Set<String> _namesOf(Piste piste) =>
      {...?piste.label?.split(',').map((name) => name.trim())};

  /// [plan] with the lift or piste [featureId] added. It may be anywhere; the way
  /// there is filled in. [near] is where the map was tapped: that part of a piste
  /// is then included. Null when nothing leads there.
  ///
  /// With [until] the piste is skied exactly to there and the next step goes on
  /// from that place. Together with [near] this is one section of the piste.
  RoutePlan? add(RoutePlan plan, String featureId, {GeoPoint? near, GeoPoint? until}) =>
      _add(plan, featureId, near: near, until: until);

  /// [plan] with the way to [goal] added: down a piste to exactly that point, up a
  /// lift, or the fastest way to any other place. A place beside the pistes is
  /// reached on foot, see [RouteStep.remainingM].
  ///
  /// [plan] itself when it ends there already, null when nothing leads there.
  RoutePlan? addPoint(RoutePlan plan, MapPoint goal) {
    if (goal.lift case final lift?) return add(plan, lift.id);
    if (distanceM(plan._end, goal.at) < 15) return plan;
    final skied =
        goal.piste == null ? null : add(plan, goal.piste!.id, near: goal.at, until: goal.at);
    return skied ?? _goTo(plan, goal.at, goal.label, on: goal.pistes);
  }

  RoutePlan? _add(RoutePlan plan, String featureId,
      {GeoPoint? near, GeoPoint? until, GeoPoint? leaveAt}) {
    final lift = _net.liftIndex(featureId), piste = _net.pisteIndex(featureId);
    if (lift == null && piste == null) return null;
    final last = plan.steps.lastOrNull;
    if (piste != null && until != null) {
      final section = _Section.of(_net, piste, near ?? until, until);
      return section == null ? null : _addSection(plan, section, leaveAt: leaveAt);
    }

    ({int node, double cost})? target(_Flood flood, {required bool passTap}) {
      if (piste != null) {
        final entry = _entry(flood, piste, near: passTap ? near : null);
        return entry == null ? null : (node: entry, cost: flood.costTo(entry));
      }
      ({int node, double cost})? best;
      for (final node in [
        _net.bottomOf(lift!),
        if (_net.map.lifts[lift].twoWay && last?.lift?.id != featureId) _net.topOf(lift),
      ]) {
        final cost = flood.costTo(node);
        if (cost < (best?.cost ?? double.infinity)) best = (node: node, cost: cost);
      }
      return best;
    }

    final wanted = _sameAs(piste);
    for (final passTap in [if (near != null) true, false]) {
      for (final flood in [
        () => _nearby(plan, 1, leaveAt: leaveAt),
        () => _everywhere(plan, wanted, keepLimit: true, leaveAt: leaveAt),
        () => _everywhere(plan, wanted, keepLimit: false, leaveAt: leaveAt),
      ]) {
        final ways = flood();
        final node = target(ways, passTap: passTap)?.node;
        if (node == null) continue;
        final (exit, way) = ways.wayTo(node);
        final ride = piste == null
            ? _rideLift(lift!, down: node == _net.topOf(lift))
            : _follow(piste, node, near: near);
        return _with(plan, exit, way, ride,
            lift: lift == null ? null : _net.map.lifts[lift],
            piste: piste == null ? null : _net.map.pistes[piste],
            down: lift != null && node == _net.topOf(lift),
            wanted: wanted);
      }
    }
    return null;
  }

  /// Tells the pieces of [piste] from all others.
  bool Function(int) _sameAs(int? piste) {
    final label = piste == null ? null : _net.map.pistes[piste].label;
    return (p) => p == piste || (label != null && _net.map.pistes[p].label == label);
  }

  RoutePlan? _addSection(RoutePlan plan, _Section section, {GeoPoint? leaveAt}) {
    final piste = section.piste, wanted = _sameAs(piste);
    _Ride skiFrom(NetAccess from) {
      final end = section.end;
      final line = [..._net.directLine(from, end)];
      // The samples of a piste lie up to 20 m apart.
      if (end.sample >= 0 && distanceM(line.last, section.until) <= 11) {
        final isBefore = line.length > 1 &&
            distanceM(line[line.length - 2], section.until) <
                distanceM(line[line.length - 2], line.last);
        if (isBefore) line.removeLast();
        line.add(section.until);
      }
      final part = _skiing(piste, line, section.secondsFrom(from)!);
      return _Ride.to(_standAt(line.last), _Stretch(piste, part, (_) => part), _net,
          metres: lineLengthM(line));
    }

    // On from the middle of the same piste.
    if (plan._stand case final stand?) {
      for (final from in stand.accesses) {
        if (from.piste != piste || from.roughM > 0 || distanceM(from.place, stand.place) > 60) {
          continue;
        }
        if (section.secondsFrom(from) == null || !section.includes(from)) continue;
        return _with(plan, null, _walking(stand.place, from), skiFrom(from),
            piste: _net.map.pistes[piste], wanted: wanted);
      }
    }
    for (final flood in [
      () => _nearby(plan, 1, leaveAt: leaveAt),
      () => _everywhere(plan, wanted, keepLimit: true, leaveAt: leaveAt),
      () => _everywhere(plan, wanted, keepLimit: false, leaveAt: leaveAt),
    ]) {
      final ways = flood();
      NetAccess? start;
      if (section.end.sample >= 0) {
        final node = _entry(ways, piste, near: section.near);
        if (node != null) start = section.startAt(node);
      } else {
        var least = double.infinity;
        for (final node in _net.nodesOfArea(piste)) {
          final from = section.startAt(node), seconds = section.secondsFrom(from);
          if (seconds == null || ways.costTo(node) + seconds >= least) continue;
          least = ways.costTo(node) + seconds;
          start = from;
        }
      }
      if (start == null || section.secondsFrom(start) == null) continue;
      final (exit, way) = ways.wayTo(start.node!);
      return _with(plan, exit, way, skiFrom(start),
          piste: _net.map.pistes[piste], wanted: wanted);
    }
    return null;
  }

  /// The fastest way to [place], on foot in the end when it is not on a piste. When
  /// it is where the pistes [on] meet, it is enough to get to one of them there.
  RoutePlan? _goTo(RoutePlan plan, GeoPoint place, String label,
      {Iterable<Piste> on = const [], GeoPoint? leaveAt}) {
    final stand = plan._stand;
    final onPiste = _net.accessOn([for (final p in on) ?_net.pisteIndex(p.id)], place);
    for (final goals in [?onPiste, _net.accessTo(place)]) {
      for (final keepLimit in const [true, false]) {
        final flood = _everywhere(plan, (_) => false, keepLimit: keepLimit, leaveAt: leaveAt);
        ({NetAccess goal, NetAccess? from, double cost})? best;
        void offer(double cost, NetAccess goal, {NetAccess? from}) {
          if (cost < (best?.cost ?? double.infinity)) best = (goal: goal, from: from, cost: cost);
        }

        for (final goal in keepLimit ? goals.accesses : goals.accesses.followedBy(goals.far)) {
          final above = goal.piste < 0 ? 0 : _levelsAbove(goal.piste);
          if (keepLimit && above > 0) continue;
          double hardship(List<GeoPoint> line) =>
              750 * goal.roughM + 30.0 * above * above * lineLengthM(line);
          final node = goal.node;
          if (node != null && flood.costTo(node).isFinite) {
            offer(
                flood.costTo(node) +
                    goal.walkSeconds +
                    goal.skiSeconds / skier.speedFactor +
                    hardship(_net.accessLine(goal, arriving: true)),
                goal);
          }
          for (final from in stand?.accesses ?? const <NetAccess>[]) {
            final ski = _net.directSkiSeconds(from, goal);
            if (ski == null) continue;
            offer(
                from.walkSeconds * (from.roughM > 0 ? 3 : 1) +
                    ski / skier.speedFactor +
                    goal.walkSeconds +
                    hardship(_net.directLine(from, goal)),
                goal,
                from: from);
          }
        }
        if (stand != null) {
          final walk = _net.directWalkSeconds(stand.place, goals.place);
          if (walk != null && (!goals.onPiste || distanceM(stand.place, place) < 40)) {
            offer(walk, NetAccess(place: stand.place, walkSeconds: walk));
          }
        }
        if (best == null) continue;

        final (:goal, :from, cost: _) = best!;
        final (exit, way) = from != null
            ? (null, [
                ..._walking(stand!.place, from),
                _skiing(goal.piste, _net.directLine(from, goal), _net.directSkiSeconds(from, goal)!),
              ])
            : goal.node == null
                ? (null, const <RoutePart>[])
                : flood.wayTo(goal.node!);
        final end = goals.onPiste ? goal.place : place;
        final walk = RoutePart(
            line: [goal.place, end], fixedSeconds: end == goal.place ? 0 : goal.walkSeconds);
        return _with(
            plan,
            exit,
            [
              ...way,
              if (from == null && goal.node != null && goal.skiSeconds > 0)
                _skiing(goal.piste, _net.accessLine(goal, arriving: true), goal.skiSeconds),
            ],
            _Ride.to(_standAt(end), _Stretch(null, walk, (_) => walk), _net),
            placeLabel: label);
      }
    }
    return null;
  }

  /// [exit] is null when the way does not begin with one of the plan's exits.
  RoutePlan _with(RoutePlan plan, _Exit? exit, List<RoutePart> found, _Ride ride,
      {Lift? lift,
      Piste? piste,
      bool down = false,
      String placeLabel = '',
      bool Function(int)? wanted}) {
    final way = <RoutePart>[];
    for (final part in [...?exit?.before, ...found]) {
      way.isNotEmpty && part.piste != null && way.last.piste == part.piste
          ? way.last = way.last._with(part)
          : way.add(part);
    }
    // Skiing the wanted piste on the way to it belongs to it.
    if (piste != null) {
      var from = way.length;
      for (var i = way.length - 1; i >= 0 && way[i].lift == null; i--) {
        final p = way[i].piste;
        if (p == null) continue;
        if (!wanted!(_net.pisteIndex(p.id)!)) break;
        from = i;
      }
      ride = ride.startingWith(way.sublist(from));
      way.removeRange(from, way.length);
    }
    final steps = [
      ...plan.steps.take(math.max(0, plan.steps.length - 1)),
      if (plan.steps.isNotEmpty)
        exit == null ? plan.steps.last : plan.steps.last._endingAt(exit),
      RouteStep._(
          lift: lift, piste: piste, down: down, placeLabel: placeLabel, way: way, ride: ride),
    ];
    return RoutePlan._(plan.start, steps, plan, plan._startStand);
  }

  /// A saved or shared route on the map of this phone. Lifts and pistes that are
  /// not on it are replaced by what is there now, or left out. Null when nothing
  /// is left.
  RoutePlan? fromStops(List<RouteStop> stops) {
    if (stops.isEmpty) return null;
    final first = stops.first;
    final lift = _net.map.liftById[first.featureId];
    final top = lift != null && distanceM(first.geo, lift.top) < distanceM(first.geo, lift.bottom);
    var plan = begin(RouteStart(
        lift == null
            ? first.geo
            : top
                ? lift.top
                : lift.bottom,
        lift: lift,
        atTop: top,
        piste: _net.map.pisteById[first.featureId]));
    GeoPoint? leaveAt;
    for (final stop in stops.skip(1)) {
      final next = stop.featureId == null
          ? _goTo(plan, stop.geo, stop.label, on: _pistesAt(stop.geo), leaveAt: leaveAt)
          : _addStop(plan, stop, leaveAt);
      if (next == null) continue;
      plan = next;
      leaveAt = stop.geo;
    }
    if (plan.steps.isEmpty) return null;
    final last = plan.steps.last;
    final exit = last._ride.exitNear(stops.last.geo);
    if (exit == null || identical(exit, last._ride.exits.last)) return plan;
    final ride = last._ride.until(exit);
    return RoutePlan._(
        plan.start,
        [
          ...plan.steps.take(plan.steps.length - 1),
          last._riding(ride.leftAt(_standAt(ride.parts.last.line.last), _net)),
        ],
        plan.undo,
        plan._startStand);
  }

  /// The pistes that meet at a junction that has been saved, none for other places.
  Iterable<Piste> _pistesAt(GeoPoint place) => [
        if (_net.pistesNear(place, 3).isNotEmpty)
          for (final p in _net.pistesNear(place, 32).keys) _net.map.pistes[p],
      ];

  RoutePlan? _addStop(RoutePlan plan, RouteStop stop, GeoPoint? leaveAt) {
    final id = _find(stop);
    if (id == null) return null;
    final whole = _add(plan, id, near: stop.geo, leaveAt: leaveAt);
    // Where pistes meet or end, the piste was left on the way to the next stop.
    if (whole?.steps.last._ride.exitNear(stop.geo, withinM: 3) != null) {
      return whole;
    }
    return _add(plan, id, until: stop.geo, leaveAt: leaveAt) ?? whole;
  }

  String? _find(RouteStop stop) {
    final id = stop.featureId;
    if (_net.map.liftById.containsKey(id) || _net.map.pisteById.containsKey(id)) return id;
    // The map has changed since: take what is there under the same name.
    for (final lift in _net.map.lifts) {
      if (stop.label.isEmpty || lift.name != stop.label) continue;
      if (distanceM(lift.top, stop.geo) < 200) return lift.id;
    }
    String? nearest;
    var best = 60.0;
    for (final piste in _net.map.pistes) {
      if (piste.isArea) continue;
      final metres = projectOnLine(stop.geo, piste.line)?.distanceM ?? double.infinity;
      final score = metres + (piste.label == stop.label ? 0 : 30);
      if (score < best) (nearest, best) = (piste.id, score);
    }
    return nearest;
  }

  // Finding ways.

  List<_Exit> _exitsOf(RoutePlan plan, GeoPoint? leaveAt) {
    if (plan._stand case final stand?) return stand.exits;
    final ride = plan.steps.last._ride;
    final chosen = leaveAt == null ? null : ride.exitNear(leaveAt);
    if (chosen != null) return [chosen];
    // A piste someone has chosen is skied at least for a while.
    const leastM = 100;
    return [
      for (final exit in ride.exits)
        if (exit.metres >= leastM || identical(exit, ride.exits.last)) exit,
    ];
  }

  Iterable<(_Exit, double)> _sources(RoutePlan plan, GeoPoint? leaveAt,
      {bool lastResort = false}) sync* {
    final exits = _exitsOf(plan, leaveAt);
    if (exits.isEmpty) return;
    final whole = exits.last.seconds;
    for (final exit in exits) {
      if (exit.extraCost >= _lastResort && !lastResort) continue;
      yield (exit, exit.extraCost + _skippedLast * (whole - exit.seconds));
    }
  }

  /// What is so close that no sign would mention the way there.
  _Flood _nearby(RoutePlan plan, double reach, {GeoPoint? leaveAt}) => _Flood(
        this,
        _sources(plan, leaveAt),
        (_, edge) => switch (edge.kind) {
          NetEdgeKind.walk => edge.seconds,
          NetEdgeKind.ski => edge.seconds * 2.5,
          NetEdgeKind.lift => null,
        },
        maxGap: _liftGap * reach,
      );

  _Flood _everywhere(RoutePlan plan, bool Function(int piste) wanted,
          {required bool keepLimit, GeoPoint? leaveAt}) =>
      _Flood(this, _sources(plan, leaveAt, lastResort: !keepLimit), (from, edge) {
        switch (edge.kind) {
          case NetEdgeKind.walk:
            return edge.seconds;
          case NetEdgeKind.lift:
            final lift = _net.map.lifts[edge.feature];
            return _router.rideSeconds(lift) + _router.waitSeconds(lift);
          case NetEdgeKind.ski:
            final seconds = edge.seconds / skier.speedFactor;
            if (wanted(edge.feature)) return seconds * 0.2;
            final above = _levelsAbove(edge.feature);
            if (above == 0) return seconds;
            if (keepLimit) return null;
            return seconds + 30 * above * above * lineLengthM(_net.lineOf(from, edge));
        }
      });

  /// How much harder than the skier likes [piste] is.
  int _levelsAbove(int piste) =>
      math.max(0, _net.difficultyOf(piste).index - skier.maxDifficulty.index);

  /// The best node to get on [piste]: as far up as possible, but not at any price.
  int? _entry(_Flood flood, int piste, {GeoPoint? near}) {
    int? best;
    var bestCost = double.infinity;
    if (_net.map.pistes[piste].isArea) {
      for (final node in _net.nodesOfArea(piste)) {
        final cost = flood.costTo(node);
        if (cost < bestCost && _belowInArea(piste, node).isNotEmpty) (best, bestCost) = (node, cost);
      }
      return best;
    }
    final junctions = _net.junctionsOf(piste);
    if (junctions.isEmpty) return null;
    final flat = _net.isFlat(piste);
    final tapped = near == null || flat ? null : _net.closestOn(piste, near)?.sample;
    final top = junctions.first, end = junctions.last;
    // Getting on for the last few metres is not what anyone means by a piste.
    final least = math.min(4, (end - top) ~/ 2);
    for (final sample in junctions) {
      if (!flat && end - sample < least) break;
      if (tapped != null && sample > tapped + 1) break;
      final node = _net.nodeOf(sample);
      final cost = flood.costTo(node) +
          (flat ? 0 : _skippedNext * _net.skiSecondsBetween(top, sample) / skier.speedFactor);
      if (cost < bestCost) (best, bestCost) = (node, cost);
    }
    return best;
  }

  // Riding.

  RoutePart _skiing(int piste, List<GeoPoint> line, double seconds) => RoutePart(
      line: line,
      piste: _net.map.pistes[piste],
      difficulty: _net.difficultyOf(piste),
      skiSeconds: seconds);

  RoutePart _partOf(int from, NetEdge edge) {
    final line = _net.lineOf(from, edge);
    switch (edge.kind) {
      case NetEdgeKind.walk:
        return RoutePart(line: line, fixedSeconds: edge.seconds);
      case NetEdgeKind.ski:
        return _skiing(edge.feature, line, edge.seconds);
      case NetEdgeKind.lift:
        final lift = _net.map.lifts[edge.feature];
        return RoutePart(
            line: line,
            lift: lift,
            waitSeconds: _router.waitSeconds(lift),
            fixedSeconds: _router.rideSeconds(lift).toDouble());
    }
  }

  _Ride _rideLift(int lift, {required bool down}) {
    final from = down ? _net.topOf(lift) : _net.bottomOf(lift);
    final to = down ? _net.bottomOf(lift) : _net.topOf(lift);
    final part = _partOf(from, NetEdge(NetEdgeKind.lift, to, lift, 0));
    return _Ride(
        stretches: [_Stretch(null, part, (_) => part)],
        exits: [_Exit(to, seconds: 0, metres: 0)],
        leadsOn: _net.leadsToLift[to]);
  }

  /// Skiing [piste] from [node] to its natural end, on through further pieces
  /// with the same name.
  _Ride _follow(int piste, int node, {GeoPoint? near}) {
    if (_net.map.pistes[piste].isArea) return _crossArea(piste, node);
    final stretches = <_Stretch>[];
    final exits = <_Exit>[];
    final visited = {piste};
    var p = piste, from = _net.sampleOf(node);
    var seconds = 0.0, metres = 0.0;
    RoutePart? walk;
    while (true) {
      final junctions = _net.junctionsOf(p);
      var end = junctions.last;
      if (_net.isFlat(p)) {
        final tapped = near == null ? null : _net.closestOn(p, near);
        final back = tapped != null && tapped.metres < 100 && tapped.sample != from
            ? tapped.sample < from
            : from - junctions.first > end - from;
        if (back) end = junctions.first;
      }
      final on = p, start = from;
      RoutePart until(int sample) => _skiing(
          on, _net.lineBetween(start, sample), _net.skiSecondsBetween(start, sample));
      final before = metres;
      for (final sample in end >= start ? junctions : junctions.reversed) {
        if (end >= start ? sample <= start : sample >= start) continue;
        final part = until(sample);
        metres = before + lineLengthM(part.line);
        exits.add(_Exit(_net.nodeOf(sample),
            seconds: seconds + part.skiSeconds,
            metres: metres,
            stretch: stretches.length + (walk == null ? 0 : 1),
            sample: sample));
      }
      if (walk != null) {
        final part = walk;
        stretches.add(_Stretch(null, part, (_) => part));
      }
      final whole = until(end);
      stretches.add(_Stretch(p, whole, until));
      seconds += whole.skiSeconds;
      final next = _continuation(p, end, visited, near);
      if (next == null) break;
      walk = RoutePart(
          line: [_net.placeOf(_net.nodeOf(end)), _net.placeOf(next)],
          fixedSeconds: distanceM(_net.placeOf(_net.nodeOf(end)), _net.placeOf(next)) / 1.2);
      p = _net.pisteOf(next)!;
      from = _net.sampleOf(next);
      visited.add(p);
    }
    final end = stretches.last.whole.line.last;
    // The station is often a little before the very end.
    final leadsOn = exits
        .followedBy([_Exit(_net.nodeOf(from), seconds: 0, metres: 0)])
        .any((e) => _net.leadsToLift[e.node] && distanceM(_net.placeOf(e.node), end) < 150);
    if (exits.isEmpty) exits.add(_Exit(_net.nodeOf(from), seconds: 0, metres: 0, sample: from));
    return _Ride(stretches: stretches, exits: exits, leadsOn: leadsOn, metres: metres);
  }

  /// Where the next piece of the same piste is entered from the end of [piste].
  int? _continuation(int piste, int end, Set<int> visited, GeoPoint? near) {
    final label = _net.map.pistes[piste].label;
    if (label == null) return null;
    final place = _net.placeOf(_net.nodeOf(end));
    int? best;
    var bestScore = 1;
    for (final sample in _net.junctionsOf(piste)) {
      final node = _net.nodeOf(sample);
      if (distanceM(_net.placeOf(node), place) > 60) continue;
      for (final edge in _net.edges[node]) {
        if (edge.kind != NetEdgeKind.walk) continue;
        final next = _net.pisteOf(edge.to);
        if (next == null || visited.contains(next)) continue;
        if (_net.map.pistes[next].label != label) continue;
        final junctions = _net.junctionsOf(next), from = _net.sampleOf(edge.to);
        // Samples are up to 20 m apart.
        var score = junctions.last - from;
        if (_net.isFlat(next)) score = math.max(score, from - junctions.first);
        final tapped = near == null ? null : _net.closestOn(next, near);
        if (tapped != null && tapped.metres < 60 && tapped.sample >= from) score += 100000;
        if (score > bestScore) (best, bestScore) = (edge.to, score);
      }
    }
    return best;
  }

  List<int> _belowInArea(int area, int node) => [
        for (final to in _net.nodesOfArea(area))
          if (distanceM(_net.placeOf(node), _net.placeOf(to)) > 60 &&
              _net.crossSeconds(area, node, to) != null)
            to,
      ];

  _Ride _crossArea(int area, int node) {
    final from = _net.placeOf(node);
    RoutePart to(int end) =>
        _skiing(area, [from, _net.placeOf(end)], _net.crossSeconds(area, node, end)!);
    double depth(int n) =>
        -(_net.placeOf(n).ele ?? 0) * 10 + distanceM(from, _net.placeOf(n));
    final ends = _belowInArea(area, node)..sort((a, b) => depth(a).compareTo(depth(b)));
    final whole = to(ends.last);
    return _Ride(
        stretches: [_Stretch(area, whole, to)],
        exits: [
          for (final end in ends)
            _Exit(end,
                seconds: to(end).skiSeconds,
                metres: distanceM(from, _net.placeOf(end)),
                sample: end),
        ],
        leadsOn: ends.any((end) => _net.leadsToLift[end]),
        metres: lineLengthM(whole.line));
  }

  final _bare = <int, bool>{};

  /// Whether [area] is all the map has of a piste. Most areas are drawn around a
  /// line, and it is the line that has the name.
  bool _isBare(int area) => _bare[area] ??= () {
        final ring = _net.map.pistes[area].line;
        final across = lineLengthM(ring) / 2;
        final pistes = {
          for (final node in _net.nodesOfArea(area))
            ?_net.pisteOf(node),
        };
        for (final p in pistes) {
          final line = _net.map.pistes[p].line;
          var inside = 0.0;
          for (var i = 0; i + 1 < line.length; i++) {
            if (insideRing(line[i], ring)) inside += distanceM(line[i], line[i + 1]);
          }
          if (inside > across * 0.3) return false;
        }
        return true;
      }();
}

/// A place to leave a ride.
class _Exit {
  _Exit(this.node,
      {required this.seconds,
      required this.metres,
      this.stretch = 0,
      this.sample = -1,
      this.extraCost = 0,
      this.before = const []});

  final int node;

  /// Relaxed skiing and metres from the beginning of the ride.
  final double seconds;
  final double metres;

  /// Which stretch it is on, and where on it.
  final int stretch;
  final int sample;

  /// At the start of a route: what it takes to get to [node].
  final double extraCost;
  final List<RoutePart> before;
}

/// A place in a plan from which one goes on, and the ways to do so.
class _Stand {
  _Stand(this.place, this.accesses, this.exits);

  final GeoPoint place;
  final List<NetAccess> accesses;

  /// The same as [accesses], for those that lead to a node.
  final List<_Exit> exits;

  bool leadsOn(SkiNetwork net) => exits.any((exit) => net.leadsToLift[exit.node]);
}

/// A piste, or a part of it, that is skied to a certain place.
class _Section {
  _Section._(this._net, this.piste, this.near, this.until, this.end);

  /// Null when [until] is not on [piste].
  static _Section? of(SkiNetwork net, int piste, GeoPoint near, GeoPoint until) {
    if (net.map.pistes[piste].isArea) {
      final place = net.grounded(until);
      return _Section._(net, piste, near, place, NetAccess(place: place, piste: piste));
    }
    final last = net.closestOn(piste, until), first = net.closestOn(piste, near);
    if (last == null || last.metres > 60) return null;
    return _Section._(
        net,
        piste,
        !net.isFlat(piste) && first!.sample > last.sample ? until : near,
        until,
        NetAccess(place: net.placeOfSample(last.sample), piste: piste, sample: last.sample));
  }

  final SkiNetwork _net;
  final int piste;

  /// What has to be on the way.
  final GeoPoint near;
  final GeoPoint until;
  final NetAccess end;

  NetAccess startAt(int node) {
    final sample = _net.sampleOf(node);
    return end.sample < 0
        ? NetAccess(place: _net.placeOf(node), node: node, piste: piste)
        // One may get on a few metres below.
        : NetAccess(
            place: _net.placeOf(node),
            node: node,
            piste: piste,
            sample: _net.isFlat(piste) ? sample : math.min(sample, end.sample));
  }

  /// Seconds a relaxed skier takes from a place on the piste, null when it is
  /// further down.
  double? secondsFrom(NetAccess from) => end.sample >= 0 && _net.isFlat(piste)
      ? _net.skiSecondsBetween(from.sample, end.sample)
      : _net.directSkiSeconds(from, end);

  /// Whether [near] is on the way from a place on the piste.
  bool includes(NetAccess from) =>
      end.sample < 0 || _net.isFlat(piste) || from.sample <= _net.closestOn(piste, near)!.sample + 1;
}

/// Skiing on one piste, or whatever else [whole] is when there is none.
class _Stretch {
  _Stretch(this.piste, this.whole, this._until);

  final int? piste;
  final RoutePart whole;
  final RoutePart Function(int sample) _until;
}

/// A lift ride, or a piste skied from where one gets on to its natural end.
class _Ride {
  _Ride(
      {required this.stretches,
      required this.exits,
      required this.leadsOn,
      this.metres = 0,
      this.stand,
      this.before = const []});

  /// One that ends at a chosen place.
  _Ride.to(_Stand this.stand, _Stretch way, SkiNetwork net, {this.metres = 0})
      : before = const [],
        stretches = [way],
        exits = stand.exits,
        leadsOn = stand.leadsOn(net);

  /// Set when it has to be left at a certain place.
  final _Stand? stand;

  /// The first part of the piste, found while looking for the way to it.
  final List<RoutePart> before;
  final List<_Stretch> stretches;

  /// In the order one gets to them.
  final List<_Exit> exits;
  final bool leadsOn;
  final double metres;

  List<RoutePart> get parts {
    final parts = <RoutePart>[];
    for (final part in before.followedBy(stretches.map((s) => s.whole))) {
      parts.isNotEmpty && part.piste != null && parts.last.piste == part.piste
          ? parts.last = parts.last._with(part)
          : parts.add(part);
    }
    return parts;
  }

  _Exit? exitNear(GeoPoint place, {double withinM = 60}) {
    _Exit? best;
    var bestM = withinM;
    for (final exit in exits) {
      if (exit.sample < 0) continue;
      final line = stretches[exit.stretch]._until(exit.sample).line;
      final metres = distanceM(line.last, place);
      if (metres < bestM) (best, bestM) = (exit, metres);
    }
    return best;
  }

  _Ride until(_Exit exit) {
    if (exit.sample < 0) return this;
    final last = stretches[exit.stretch];
    return _Ride(
        before: before,
        stretches: [
          ...stretches.take(exit.stretch),
          _Stretch(last.piste, last._until(exit.sample), last._until),
        ],
        exits: exits.sublist(0, exits.indexOf(exit) + 1),
        leadsOn: true,
        metres: exit.metres);
  }

  _Ride startingWith(List<RoutePart> parts) => parts.isEmpty
      ? this
      : _Ride(
          before: parts,
          stretches: stretches,
          exits: exits,
          leadsOn: leadsOn,
          metres: metres,
          stand: stand);

  _Ride leftAt(_Stand stand, SkiNetwork net) => _Ride(
      before: before,
      stretches: stretches,
      exits: stand.exits,
      leadsOn: stand.leadsOn(net),
      metres: metres,
      stand: stand);
}

/// The cheapest ways from the places where one can leave the plan.
class _Flood {
  _Flood(this._planner, Iterable<(_Exit, double)> sources,
      double? Function(int from, NetEdge edge) costOf,
      {double maxGap = double.infinity}) {
    final queue = CostQueue();
    void reach(int node, double cost, double gap, int from, NetEdge? edge, _Exit exit) {
      if (cost >= _cost[node]) return;
      if (_cost[node].isInfinite) nodes.add(node);
      _cost[node] = cost;
      _gap[node] = gap;
      _from[node] = from;
      _edge[node] = edge;
      _exit[node] = exit;
      queue.add(cost, node);
    }

    for (final (exit, cost) in sources) {
      reach(exit.node, cost, 0, -1, null, exit);
    }
    while (queue.isNotEmpty) {
      final (cost, node) = queue.removeFirst();
      if (cost > _cost[node]) continue;
      for (final edge in _planner._net.edges[node]) {
        final step = costOf(node, edge);
        if (step == null || _gap[node] + step > maxGap) continue;
        reach(edge.to, cost + step, _gap[node] + step, node, edge, _exit[node]!);
      }
    }
  }

  final RoutePlanner _planner;
  final nodes = <int>[];
  late final _count = _planner._net.nodeCount;
  late final _cost = Float64List(_count)..fillRange(0, _count, double.infinity);
  late final _gap = Float64List(_count);
  late final _from = Int32List(_count);
  late final _edge = List<NetEdge?>.filled(_count, null);
  late final _exit = List<_Exit?>.filled(_count, null);

  double costTo(int node) => _cost[node];
  double gapTo(int node) => _cost[node].isFinite ? _gap[node] : double.infinity;

  (_Exit, List<RoutePart>) wayTo(int node) {
    final steps = <RoutePart>[];
    for (var at = node; _edge[at] != null; at = _from[at]) {
      steps.add(_planner._partOf(_from[at], _edge[at]!));
    }
    return (_exit[node]!, steps.reversed.toList());
  }
}
