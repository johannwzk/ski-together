import 'dart:typed_data';

import 'geo.dart';
import 'lift_times.dart';
import 'network.dart';
import 'ski_map.dart';

/// What someone skis and how fast.
class SkierProfile {
  const SkierProfile({this.maxDifficulty = Difficulty.advanced, this.speedFactor = 1});

  /// Hardest piste a route may use.
  final Difficulty maxDifficulty;

  /// 1 is a relaxed holiday skier, 2 skis twice as fast.
  final double speedFactor;
}

/// One lift ride, one piste or, with neither, a short walk or traverse.
class RouteLeg {
  const RouteLeg({this.lift, this.piste, required this.seconds, required this.line});

  final Lift? lift;
  final Piste? piste;

  /// Includes the usual queue for lifts.
  final double seconds;
  final List<GeoPoint> line;
}

class SkiRoute {
  const SkiRoute(this.legs);

  final List<RouteLeg> legs;
  double get seconds => legs.fold(0, (sum, leg) => sum + leg.seconds);
}

/// Fastest ways through the lifts and pistes of a map. Build it once per map;
/// a route then takes a few milliseconds.
class SkiRouter {
  SkiRouter(SkiMap map, {int Function(Lift)? rideSeconds})
      : _net = SkiNetwork(map),
        _rideSeconds = rideSeconds ?? ((lift) => estimateLiftRide(lift).seconds);

  final SkiNetwork _net;
  final int Function(Lift) _rideSeconds;

  /// The fastest way, or null when [to] cannot be reached within the skier's
  /// limits. Someone on a lift ([onLiftId]) first rides it to the top.
  SkiRoute? route(GeoPoint from, GeoPoint to, SkierProfile skier, {String? onLiftId}) =>
      reachFrom(from, skier, onLiftId: onLiftId).routeTo(to);

  /// All ways from one place at once, for asking about many destinations.
  RouteReach reachFrom(GeoPoint from, SkierProfile skier, {String? onLiftId}) =>
      RouteReach._(this, from, skier, onLiftId);

  /// Seconds until each of [people] is at [to], null unless all can get there.
  List<double>? arrivals(Iterable<RouteReach> people, GeoPoint to) {
    final destination = _net.accessTo(to);
    final seconds = <double>[];
    for (final person in people) {
      final arrival = person._secondsTo(destination);
      if (arrival == null) return null;
      seconds.add(arrival);
    }
    return seconds;
  }

  /// Places where two pistes with different names meet.
  Iterable<({GeoPoint place, Piste a, Piste b})> get junctions => _net.junctions();
}

/// Everything one skier can reach from one place.
class RouteReach {
  RouteReach._(this._router, GeoPoint from, this._skier, String? onLiftId)
      : _cost = Float64List(_router._net.nodeCount)
          ..fillRange(0, _router._net.nodeCount, double.infinity),
        _cameFrom = List.filled(_router._net.nodeCount, null) {
    final lift = onLiftId == null ? null : _net.map.liftById[onLiftId];
    if (lift != null) {
      _from = lift.top;
      _firstLeg = _restOfRide(lift, from);
      _access = [NetAccess(place: lift.top, node: _net.topOf(_net.map.lifts.indexOf(lift)))];
    } else {
      _from = from;
      _access = _net.accessFrom(from);
    }
    _search();
  }

  final SkiRouter _router;
  final SkierProfile _skier;
  final Float64List _cost;
  final List<({int node, NetEdge? edge, NetAccess? start})?> _cameFrom;
  late final GeoPoint _from;
  late final List<NetAccess> _access;
  RouteLeg? _firstLeg;
  final _rides = <int, double>{};

  SkiNetwork get _net => _router._net;

  RouteLeg _restOfRide(Lift lift, GeoPoint from) {
    final at = projectOnLine(from, lift.line)!;
    return RouteLeg(
      lift: lift,
      seconds: _router._rideSeconds(lift) * (1 - at.fraction),
      line: [at.point, ...lift.line.skip(at.segmentIndex + 1)],
    );
  }

  bool _allowed(int piste) => _net.difficultyOf(piste).index <= _skier.maxDifficulty.index;

  double _seconds(NetEdge e) => switch (e.kind) {
        NetEdgeKind.walk => e.seconds,
        NetEdgeKind.ski => e.seconds / _skier.speedFactor,
        NetEdgeKind.lift => _rides[e.feature] ??= _ride(_net.map.lifts[e.feature]),
      };

  /// Riding plus a usual wait: a short queue, or for a cabin or a train that
  /// runs to a timetable, half the time between two of them.
  double _ride(Lift lift) =>
      _router._rideSeconds(lift) +
      switch (lift.type) {
        LiftType.magicCarpet || LiftType.ropeTow => 20.0,
        LiftType.platter || LiftType.tBar || LiftType.jBar || LiftType.dragLift => 45.0,
        LiftType.cableCar || LiftType.funicular || LiftType.railway => 300.0,
        _ => 90.0,
      };

  /// Seconds for getting on or off the network, infinite when too difficult.
  double _accessSeconds(NetAccess a) => a.piste >= 0 && !_allowed(a.piste)
      ? double.infinity
      : a.walkSeconds + a.skiSeconds / _skier.speedFactor;

  void _search() {
    final queue = _Queue();
    for (final start in _access) {
      final node = start.node;
      if (node == null) continue;
      final cost = _accessSeconds(start);
      if (cost < _cost[node]) {
        _cost[node] = cost;
        _cameFrom[node] = (node: -1, edge: null, start: start);
        queue.add(cost, node);
      }
    }
    while (queue.isNotEmpty) {
      final (cost, node) = queue.removeFirst();
      if (cost > _cost[node]) continue;
      for (final edge in _net.edges[node]) {
        if (edge.kind == NetEdgeKind.ski && !_allowed(edge.feature)) continue;
        final next = cost + _seconds(edge);
        if (next < _cost[edge.to]) {
          _cost[edge.to] = next;
          _cameFrom[edge.to] = (node: node, edge: edge, start: null);
          queue.add(next, edge.to);
        }
      }
    }
  }

  /// Seconds until [to], null when out of reach.
  double? secondsTo(GeoPoint to) => _secondsTo(_net.accessTo(to));

  double? _secondsTo(NetDestination to) {
    final best = _best(to);
    return best == null ? null : best.seconds + (_firstLeg?.seconds ?? 0);
  }

  /// The best arrival: through [goal], straight down one piste when [direct] is
  /// set as well, or on foot when there is no goal.
  ({double seconds, NetAccess? goal, NetAccess? direct})? _best(NetDestination to) {
    var best = (
      seconds: _net.directWalkSeconds(_from, to.place) ?? double.infinity,
      goal: null as NetAccess?,
      direct: null as NetAccess?,
    );
    for (final goal in to.accesses) {
      final node = goal.node;
      if (node != null && _cost[node] + _accessSeconds(goal) < best.seconds) {
        best = (seconds: _cost[node] + _accessSeconds(goal), goal: goal, direct: null);
      }
      if (goal.piste < 0 || !_allowed(goal.piste)) continue;
      for (final start in _access) {
        final ski = _net.directSkiSeconds(start, goal);
        if (ski == null) continue;
        final seconds = start.walkSeconds + ski / _skier.speedFactor + goal.walkSeconds;
        if (seconds < best.seconds) best = (seconds: seconds, goal: goal, direct: start);
      }
    }
    return best.seconds.isFinite ? best : null;
  }

  /// The way to [to], null when out of reach.
  SkiRoute? routeTo(GeoPoint to) {
    final best = _best(_net.accessTo(to));
    if (best == null) return null;
    final legs = _Legs(_net, _allowed, _firstLeg);
    final goal = best.goal, direct = best.direct;
    if (goal == null) {
      legs.add(best.seconds, [_from, to]);
      return SkiRoute(legs.finish());
    }
    if (direct != null) {
      legs.add(direct.walkSeconds, [_from, direct.place]);
      legs.add(_net.directSkiSeconds(direct, goal)! / _skier.speedFactor,
          _net.directLine(direct, goal), piste: goal.piste);
    } else {
      final steps = <(int, NetEdge)>[];
      var step = _cameFrom[goal.node!]!;
      while (step.start == null) {
        steps.add((step.node, step.edge!));
        step = _cameFrom[step.node]!;
      }
      final start = step.start!;
      legs.add(start.walkSeconds, [_from, start.place]);
      legs.add(start.skiSeconds / _skier.speedFactor, _net.accessLine(start, arriving: false),
          piste: start.piste);
      for (final (from, edge) in steps.reversed) {
        legs.add(_seconds(edge), _net.lineOf(from, edge),
            lift: edge.kind == NetEdgeKind.lift ? edge.feature : -1,
            piste: edge.kind == NetEdgeKind.ski ? edge.feature : -1);
      }
      legs.add(goal.skiSeconds / _skier.speedFactor, _net.accessLine(goal, arriving: true),
          piste: goal.piste);
    }
    legs.add(goal.walkSeconds, [goal.place, to]);
    return SkiRoute(legs.finish());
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

/// Binary heap of (cost, node).
class _Queue {
  final _heap = <(double, int)>[];

  bool get isNotEmpty => _heap.isNotEmpty;

  void add(double cost, int node) {
    var i = _heap.length;
    _heap.add((cost, node));
    while (i > 0) {
      final parent = (i - 1) >> 1;
      if (_heap[parent].$1 <= cost) break;
      _heap[i] = _heap[parent];
      i = parent;
    }
    _heap[i] = (cost, node);
  }

  (double, int) removeFirst() {
    final first = _heap.first;
    final last = _heap.removeLast();
    if (_heap.isEmpty) return first;
    var i = 0;
    while (true) {
      var child = 2 * i + 1;
      if (child >= _heap.length) break;
      if (child + 1 < _heap.length && _heap[child + 1].$1 < _heap[child].$1) child++;
      if (_heap[child].$1 >= last.$1) break;
      _heap[i] = _heap[child];
      i = child;
    }
    _heap[i] = last;
    return first;
  }
}
