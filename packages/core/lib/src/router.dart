import 'dart:typed_data';

import 'geo.dart';
import 'junctions.dart';
import 'lift_times.dart';
import 'map_point.dart';
import 'network.dart';
import 'pace.dart';
import 'queue.dart';
import 'ski_map.dart';

/// What someone skis and how fast.
///
/// A route goes beyond [maxDifficulty] only when there is no other way.
class SkierProfile {
  const SkierProfile({this.maxDifficulty = Difficulty.advanced, this.speedFactor = 1});

  /// Hardest piste this person likes to ski.
  final Difficulty maxDifficulty;

  /// 1 is a relaxed holiday skier, 2 skis twice as fast. See [learnPace].
  final double speedFactor;
}

/// One lift ride, one piste or, with neither, a short walk or traverse.
class RouteLeg {
  const RouteLeg({this.lift, this.piste, required this.seconds, required this.line});

  final Lift? lift;
  final Piste? piste;

  /// For lifts this includes queue and gathering, see [liftWaitSeconds].
  final double seconds;
  final List<GeoPoint> line;
}

class SkiRoute {
  const SkiRoute(this.legs,
      {this.aboveLimitM = const {}, this.skiRoutesUngroomed = false, this.leavesPistesAt});

  final List<RouteLeg> legs;

  /// Metres on pistes above the skier's limit, by difficulty, hardest first.
  /// Empty when the route keeps to the limit; merely crossing a harder piste
  /// does not count.
  final Map<Difficulty, double> aboveLimitM;

  /// Whether the map says of all ski routes in [aboveLimitM] that they are not
  /// groomed, see [Piste.isUngroomed].
  final bool skiRoutesUngroomed;

  /// Where the last lift or piste is left to walk to a place beside it. Null when
  /// the way ends on a piste or at a station.
  final GeoPoint? leavesPistesAt;

  /// Metres on foot from [leavesPistesAt], through ground the map does not know.
  double get remainingM =>
      leavesPistesAt == null ? 0 : distanceM(leavesPistesAt!, legs.last.line.last);

  double get seconds => legs.fold(0, (sum, leg) => sum + leg.seconds);

  /// Whether a lift has to be taken; one already ridden, [onLiftId], does not count.
  bool needsLift({String? onLiftId}) {
    final riding = onLiftId != null && legs.firstOrNull?.lift?.id == onLiftId;
    return legs.skip(riding ? 1 : 0).any((leg) => leg.lift != null);
  }
}

/// Why there is no way to a place.
enum OutOfReach {
  /// The person is more than 2 km from all lifts and pistes on the map.
  startOffMap,

  /// The same for the place they want to go to.
  goalOffMap,

  /// Both are on the map, but nothing leads from one to the other: another ski
  /// area, or up a slope without a lift.
  notConnected,
}

/// When someone arrives, and how much the way asks of them: [aboveLimitM] are
/// the metres on pistes above their limit, [hardship] weighs them by how far above.
typedef RouteArrival = ({double seconds, double hardship, double aboveLimitM});

/// Usual seconds lost at a lift: the queue below, and gathering again above.
///
/// A cabin or train that runs to a timetable costs half the time between two.
double liftWaitSeconds(Lift lift) => switch (lift.type) {
      LiftType.magicCarpet || LiftType.ropeTow => 30,
      LiftType.platter || LiftType.tBar || LiftType.jBar || LiftType.dragLift => 120,
      LiftType.cableCar || LiftType.funicular || LiftType.railway => 420,
      _ => 240,
    };

/// Fastest ways through the lifts and pistes of a map. Build it once per map;
/// a route then takes a few milliseconds.
class SkiRouter {
  SkiRouter(
    SkiMap map, {
    int Function(Lift)? rideSeconds,
    this.waitSeconds = liftWaitSeconds,
  })  : _net = SkiNetwork(map),
        _rideSeconds = rideSeconds ?? ((lift) => estimateLiftRide(lift).seconds);

  final SkiNetwork _net;
  final int Function(Lift) _rideSeconds;

  /// For the planner, which works on the same network.
  SkiNetwork get network => _net;

  /// Seconds from getting on to getting off.
  int rideSeconds(Lift lift) => _rideSeconds(lift);

  /// Seconds lost at a lift besides the ride.
  final double Function(Lift) waitSeconds;

  /// The fastest way within the skier's limit. If there is none, one that goes
  /// beyond it as little as possible, see [SkiRoute.aboveLimitM]. Null only when
  /// [to] is out of reach, see [RouteReach.outOfReach].
  ///
  /// Someone on a lift ([onLiftId]) first rides it to the top, or to the bottom
  /// when they ride [down], see [ridesDown].
  SkiRoute? route(GeoPoint from, GeoPoint to, SkierProfile skier,
          {String? onLiftId, bool down = false}) =>
      reachFrom(from, skier, onLiftId: onLiftId, down: down).routeTo(to);

  /// All ways from one place at once, for asking about many destinations.
  RouteReach reachFrom(GeoPoint from, SkierProfile skier, {String? onLiftId, bool down = false}) =>
      RouteReach._(this, from, skier, onLiftId, down);

  /// When each of [people] is at [to], null for those who cannot get there.
  List<RouteArrival?> arrivals(Iterable<RouteReach> people, GeoPoint to) {
    final destination = _net.accessTo(to);
    return [for (final person in people) person._arrival(destination)];
  }

  /// What someone who tapped the map at [tap] means. Stations, huts and junctions
  /// win against the line of a lift or piste. When nothing is within [reachM] it
  /// is a free place, never null.
  ///
  /// [junctionM] is the reach of junctions, 0 while the map does not show them.
  MapPoint pointAt(GeoPoint tap, {required double reachM, double? junctionM}) =>
      findPointAt(_net, junctionM == 0 ? const [] : mapJunctions, tap,
          reachM: reachM, junctionM: junctionM ?? reachM);

  /// Where one can change between pistes, to be shown on the map.
  late final List<Junction> mapJunctions = findJunctions(_net);

  /// Places where two pistes with different names meet in only one place, so that
  /// their names tell people where to meet.
  Iterable<({GeoPoint place, Piste a, Piste b})> get junctions => _net.junctions();
}

/// Everything one skier can reach from one place.
class RouteReach {
  RouteReach._(this._router, GeoPoint from, this._skier, String? onLiftId, bool down) {
    final lift = onLiftId == null ? null : _net.map.liftById[onLiftId];
    if (lift != null) {
      final i = _net.map.lifts.indexOf(lift);
      _from = down ? lift.bottom : lift.top;
      _firstLeg = _restOfRide(lift, from, down);
      _lift = NetAccess(place: _from, node: down ? _net.bottomOf(i) : _net.topOf(i));
    } else {
      _from = from;
    }
  }

  final SkiRouter _router;
  final SkierProfile _skier;
  late final GeoPoint _from;
  NetAccess? _lift;
  RouteLeg? _firstLeg;
  final _rides = <int, double>{};

  late final _atBottom = _net.isAtBottom(_from);
  late final _withinLimit = _Search(this, keepLimit: true);
  late final _anyWay = _Search(this, keepLimit: false);

  SkiNetwork get _net => _router._net;

  RouteLeg _restOfRide(Lift lift, GeoPoint from, bool down) {
    final at = projectOnLine(from, lift.line)!;
    final line = lift.line, next = at.segmentIndex + 1;
    return RouteLeg(
      lift: lift,
      seconds: _router._rideSeconds(lift) * (down ? at.fraction : 1 - at.fraction),
      line: [at.point, ...down ? line.take(next).toList().reversed : line.skip(next)],
    );
  }

  /// How much worse a metre on [piste] is than one within the limit: 0 when it
  /// is within, 1 for one level above, more than proportionally for the next.
  double _hardness(int piste) {
    if (piste < 0) return 0;
    final above = _net.difficultyOf(piste).index - _skier.maxDifficulty.index;
    return above <= 0 ? 0 : (above * above).toDouble();
  }

  double _seconds(NetEdge e) => switch (e.kind) {
        NetEdgeKind.walk => e.seconds,
        NetEdgeKind.ski => e.seconds / _skier.speedFactor,
        NetEdgeKind.lift => _rides[e.feature] ??= _ride(_net.map.lifts[e.feature]),
      };

  double _ride(Lift lift) => _router._rideSeconds(lift) + _router.waitSeconds(lift);

  double _accessSeconds(NetAccess a) => a.walkSeconds + a.skiSeconds / _skier.speedFactor;

  _Arrival? _best(NetDestination to) {
    final best = _withinLimit.best(to) ?? _anyWay.best(to);
    if (best == null) return null;
    // Nobody rides up the mountain to get to the other end of the village.
    // Higher up, there may be a gorge between two places of the same height.
    if (!_atBottom) return best;
    final walk = _net.valleyWalkSeconds(_from, to.place);
    return walk == null || walk > best.seconds / 2 || !_net.isAtBottom(to.place)
        ? best
        : _Arrival(best.search, walk);
  }

  RouteArrival? _arrival(NetDestination to) {
    final best = _best(to);
    return best == null
        ? null
        : (
            seconds: best.seconds + (_firstLeg?.seconds ?? 0),
            hardship: best.hardship,
            aboveLimitM: best.aboveLimitM,
          );
  }

  /// Arriving on one of [pistes] if possible.
  NetDestination _destination(GeoPoint to, Iterable<Piste> pistes) {
    final on = _net.accessOn([for (final p in pistes) ?_net.pisteIndex(p.id)], to);
    return on != null && _best(on) != null ? on : _net.accessTo(to);
  }

  /// Null when [to] is out of reach. See [routeTo] for [on].
  RouteArrival? arrivalAt(GeoPoint to, {Iterable<Piste> on = const []}) =>
      _arrival(_destination(to, on));

  /// Seconds until [to], null when out of reach. See [routeTo] for [on].
  double? secondsTo(GeoPoint to, {Iterable<Piste> on = const []}) =>
      arrivalAt(to, on: on)?.seconds;

  /// Why there is no way to [to], null when there is one.
  OutOfReach? outOfReach(GeoPoint to) {
    final destination = _net.accessTo(to);
    if (_best(destination) != null) return null;
    if (_anyWay.starts.isEmpty) return OutOfReach.startOffMap;
    if (destination.accesses.isEmpty && destination.far.isEmpty) return OutOfReach.goalOffMap;
    return OutOfReach.notConnected;
  }

  /// The way to [to], null when out of reach.
  ///
  /// A place on a piste should name it in [on], see [MapPoint.pistes]. Otherwise
  /// the way may end with a walk over from another one close by.
  SkiRoute? routeTo(GeoPoint to, {Iterable<Piste> on = const []}) {
    final best = _best(_destination(to, on));
    return best?.search.route(best, to);
  }
}

/// The best arrival: through [goal], straight down one piste when [direct] is
/// set as well, or on foot when there is no goal.
class _Arrival {
  const _Arrival(this.search, this.seconds,
      {this.hardship = 0, this.aboveLimitM = 0, this.goal, this.direct});

  final _Search search;
  final double seconds;
  final double hardship;
  final double aboveLimitM;
  final NetAccess? goal;
  final NetAccess? direct;

  double get cost => _costOf(seconds, hardship);
}

/// Hardship counts metres above the limit. Half a minute each is a lot, yet does
/// not send anyone through half the area to save a few of them.
double _costOf(double seconds, double hardship) => seconds + 30 * hardship;

/// The cheapest ways from one place to all nodes.
class _Search {
  _Search(this._reach, {required this.keepLimit}) {
    final lift = _reach._lift;
    if (lift != null) {
      starts.add(lift);
    } else {
      starts.addAll(_net.accessFrom(_reach._from, usable: keepLimit ? _usable : null));
      if (!keepLimit && starts.isNotEmpty) {
        starts.addAll(_net.valleyAccesses(_reach._from, leaving: true));
      }
    }
    _run(starts);
    // Nothing near, or only something that ends in the woods.
    if (!keepLimit && lift == null && !_reachesLift) {
      final far = _net.farAccesses(_reach._from, leaving: true);
      starts.addAll(far);
      _run(far);
    }
  }

  /// Walking through unknown ground is the last resort, worse than any piste
  /// that most people would call too hard.
  static const _roughHardness = 25.0;

  final RouteReach _reach;

  /// Whether pistes above the limit and long walks are out of the question.
  final bool keepLimit;
  final starts = <NetAccess>[];

  late final _seconds = Float64List(_net.nodeCount);
  late final _hardship = Float64List(_net.nodeCount);
  late final _aboveLimitM = Float64List(_net.nodeCount);
  late final _cost = Float64List(_net.nodeCount)..fillRange(0, _net.nodeCount, double.infinity);
  late final _cameFrom =
      List<({int node, NetEdge? edge, NetAccess? start})?>.filled(_net.nodeCount, null);

  SkiNetwork get _net => _reach._net;

  bool _allowed(int piste) => !keepLimit || _reach._hardness(piste) == 0;
  bool _usable(NetAccess a) => _allowed(a.piste);

  bool get _reachesLift {
    for (var i = 0; i < _net.map.lifts.length; i++) {
      if (_cost[_net.bottomOf(i)].isFinite) return true;
    }
    return false;
  }

  double _accessAboveM(NetAccess a, {required bool arriving}) =>
      _reach._hardness(a.piste) == 0 || a.node == null
          ? 0
          : lineLengthM(_net.accessLine(a, arriving: arriving));

  double _accessHardship(NetAccess a, double aboveM) =>
      _reach._hardness(a.piste) * aboveM + _roughHardness * a.roughM;

  void _run(Iterable<NetAccess> starts) {
    final queue = CostQueue();
    void arrive(int node, double seconds, double hardship, double aboveM,
        ({int node, NetEdge? edge, NetAccess? start}) step) {
      final cost = _costOf(seconds, hardship);
      if (cost >= _cost[node]) return;
      _cost[node] = cost;
      _seconds[node] = seconds;
      _hardship[node] = hardship;
      _aboveLimitM[node] = aboveM;
      _cameFrom[node] = step;
      queue.add(cost, node);
    }

    for (final start in starts) {
      final node = start.node;
      if (node == null || !_usable(start)) continue;
      final aboveM = _accessAboveM(start, arriving: false);
      arrive(node, _reach._accessSeconds(start), _accessHardship(start, aboveM), aboveM,
          (node: -1, edge: null, start: start));
    }
    while (queue.isNotEmpty) {
      final (cost, node) = queue.removeFirst();
      if (cost > _cost[node]) continue;
      for (final edge in _net.edges[node]) {
        if (edge.kind == NetEdgeKind.ski && !_allowed(edge.feature)) continue;
        final hardness = edge.kind == NetEdgeKind.ski ? _reach._hardness(edge.feature) : 0.0;
        final aboveM = hardness == 0 ? 0.0 : lineLengthM(_net.lineOf(node, edge));
        arrive(edge.to, _seconds[node] + _reach._seconds(edge), _hardship[node] + hardness * aboveM,
            _aboveLimitM[node] + aboveM, (node: node, edge: edge, start: null));
      }
    }
  }

  _Arrival? best(NetDestination to) {
    _Arrival? best;
    void offer(double seconds,
        {double hardship = 0, double aboveM = 0, NetAccess? goal, NetAccess? direct}) {
      if (_costOf(seconds, hardship) < (best?.cost ?? double.infinity)) {
        best = _Arrival(this, seconds,
            hardship: hardship, aboveLimitM: aboveM, goal: goal, direct: direct);
      }
    }

    final from = _reach._from;
    final walk = _net.directWalkSeconds(from, to.place);
    if (walk != null && (!to.onPiste || distanceM(from, to.place) < 40)) offer(walk);
    if (!keepLimit) {
      final far = _net.valleyWalkSeconds(from, to.place);
      if (far != null) offer(far, hardship: _roughHardness * distanceM(from, to.place));
    }
    for (final goal in keepLimit ? to.accesses : to.accesses.followedBy(to.far)) {
      if (!_usable(goal)) continue;
      final node = goal.node;
      if (node != null && _cost[node].isFinite) {
        final aboveM = _accessAboveM(goal, arriving: true);
        offer(_seconds[node] + _reach._accessSeconds(goal),
            hardship: _hardship[node] + _accessHardship(goal, aboveM),
            aboveM: _aboveLimitM[node] + aboveM,
            goal: goal);
      }
      if (goal.piste < 0) continue;
      for (final start in starts) {
        final ski = _net.directSkiSeconds(start, goal);
        if (ski == null) continue;
        final hardness = _reach._hardness(goal.piste);
        final aboveM = hardness == 0 ? 0.0 : lineLengthM(_net.directLine(start, goal));
        offer(start.walkSeconds + ski / _reach._skier.speedFactor + goal.walkSeconds,
            hardship: _roughHardness * (start.roughM + goal.roughM) + hardness * aboveM,
            aboveM: aboveM,
            goal: goal,
            direct: start);
      }
    }
    return best;
  }

  /// The way of [best], one of this search's arrivals, to [to].
  SkiRoute route(_Arrival best, GeoPoint to) {
    final from = _reach._from, speed = _reach._skier.speedFactor;
    final legs = _Legs(_net, _allowed, _reach._firstLeg);
    final above = <Difficulty, double>{};
    var maybeGroomedM = 0.0;
    void ski(double seconds, List<GeoPoint> line, int piste) {
      legs.add(seconds, line, piste: piste);
      if (_reach._hardness(piste) == 0) return;
      final difficulty = _net.difficultyOf(piste), metres = lineLengthM(line);
      above.update(difficulty, (m) => m + metres, ifAbsent: () => metres);
      if (difficulty == Difficulty.freeride && !_net.map.pistes[piste].isUngroomed) {
        maybeGroomedM += metres;
      }
    }

    final goal = best.goal, direct = best.direct;
    if (goal == null) {
      legs.add(best.seconds, [from, to]);
      return SkiRoute(legs.finish(), leavesPistesAt: from);
    }
    if (direct != null) {
      legs.add(direct.walkSeconds, [from, direct.place]);
      ski(_net.directSkiSeconds(direct, goal)! / speed, _net.directLine(direct, goal), goal.piste);
    } else {
      final steps = <(int, NetEdge)>[];
      var step = _cameFrom[goal.node!]!;
      while (step.start == null) {
        steps.add((step.node, step.edge!));
        step = _cameFrom[step.node]!;
      }
      final start = step.start!;
      legs.add(start.walkSeconds, [from, start.place]);
      ski(start.skiSeconds / speed, _net.accessLine(start, arriving: false), start.piste);
      for (final (node, edge) in steps.reversed) {
        final seconds = _reach._seconds(edge), line = _net.lineOf(node, edge);
        edge.kind == NetEdgeKind.ski
            ? ski(seconds, line, edge.feature)
            : legs.add(seconds, line, lift: edge.kind == NetEdgeKind.lift ? edge.feature : -1);
      }
      ski(goal.skiSeconds / speed, _net.accessLine(goal, arriving: true), goal.piste);
    }
    legs.add(goal.walkSeconds, [goal.place, to]);

    const crossingM = 25;
    final hardest = above.entries.where((e) => e.value > crossingM).toList()
      ..sort((a, b) => b.key.index.compareTo(a.key.index));
    return SkiRoute(
      legs.finish(),
      aboveLimitM: Map.fromEntries(hardest),
      skiRoutesUngroomed: above.containsKey(Difficulty.freeride) && maybeGroomedM <= crossingM,
      leavesPistesAt: distanceM(goal.place, to) > 25 ? goal.place : null,
    );
  }
}

/// Joins the many small steps of a path into legs a person would name.
class _Legs {
  _Legs(this._net, this._allowed, RouteLeg? first) : _legs = [?first];

  final SkiNetwork _net;
  final bool Function(int piste) _allowed;
  final List<RouteLeg> _legs;

  // The piste being skied, as drawn on the map.
  int _piste = -1;

  void add(double seconds, List<GeoPoint> line, {int lift = -1, int piste = -1}) {
    if (seconds <= 0 && line.length < 2) return;
    if (_legs.isNotEmpty && piste >= 0 && piste == _piste) {
      _legs.add(_join(_legs.removeLast(), RouteLeg(seconds: seconds, line: line)));
    } else {
      _legs.add(RouteLeg(
          lift: lift < 0 ? null : _net.map.lifts[lift],
          piste: piste < 0 ? null : _net.map.pistes[piste],
          seconds: seconds,
          line: line));
    }
    _piste = piste;
  }

  static RouteLeg _join(RouteLeg a, RouteLeg b, {Piste? as}) => RouteLeg(
      lift: a.lift,
      piste: as ?? a.piste ?? b.piste,
      seconds: a.seconds + b.seconds,
      line: [...a.line, ...b.line.skip(a.line.last == b.line.first ? 1 : 0)]);

  /// Gives areas the name of the piste through them, then drops what nobody
  /// would mention: crossing another piste, or a few steps on foot.
  List<RouteLeg> finish() {
    final out = <RouteLeg>[];
    void add(RouteLeg leg) {
      final last = out.lastOrNull;
      if (last?.piste != null && leg.piste != null && _same(last!.piste!, leg.piste!)) {
        out.last = _join(last, leg);
      } else {
        out.add(leg);
      }
    }

    for (final leg in _legs) {
      final piste = leg.piste;
      add(piste == null || !piste.isArea
          ? leg
          : RouteLeg(
              piste: _net.nameArea(_net.map.pistes.indexOf(piste), leg.line, _allowed),
              seconds: leg.seconds,
              line: leg.line));
    }

    final named = out.toList();
    out.clear();
    for (final leg in named) {
      if (leg.lift == null && out.isNotEmpty && out.last.lift == null && _isShort(leg)) {
        out.last = _join(out.last, leg);
      } else if (leg.lift == null && out.isNotEmpty && out.last.lift == null && _isShort(out.last)) {
        // A short start belongs to what follows.
        final start = out.removeLast();
        add(_join(start, leg, as: leg.piste));
      } else {
        add(leg);
      }
    }
    // Steps next to a lift are no leg either, but they do take their time.
    final legs = <RouteLeg>[];
    var steps = 0.0;
    for (final leg in out) {
      if (leg.lift == null && leg.piste == null && out.length > 1 && _isShort(leg)) {
        steps += leg.seconds;
      } else {
        legs.add(_later(leg, steps));
        steps = 0;
      }
    }
    if (legs.isNotEmpty) legs.last = _later(legs.last, steps);
    return legs;
  }

  static RouteLeg _later(RouteLeg leg, double seconds) => RouteLeg(
      lift: leg.lift, piste: leg.piste, seconds: leg.seconds + seconds, line: leg.line);

  static bool _same(Piste a, Piste b) => a.id == b.id || (a.label != null && a.label == b.label);
  static bool _isShort(RouteLeg leg) => lineLengthM(leg.line) < (leg.piste == null ? 40 : 100);
}
