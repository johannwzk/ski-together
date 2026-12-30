import 'dart:math' as math;

import 'geo.dart';
import 'ski_map.dart';
import 'spatial.dart';

enum NetEdgeKind { walk, ski, lift }

/// A step to node [to]. [feature] indexes the lift or piste used. [seconds] is
/// for a relaxed skier; lifts are timed by the router instead.
class NetEdge {
  const NetEdge(this.kind, this.to, this.feature, this.seconds);

  final NetEdgeKind kind;
  final int to;
  final int feature;
  final double seconds;
}

/// A way between any place and a node: some walking, then some skiing on
/// [piste] (or the other way round when it leads to a destination).
class NetAccess {
  const NetAccess({
    required this.place,
    this.node,
    this.piste = -1,
    this.sample = -1,
    this.walkSeconds = 0,
    this.skiSeconds = 0,
    this.roughM = 0,
  });

  /// Where the walking meets the network.
  final GeoPoint place;

  /// Null when the piste has no junction in that direction.
  final int? node;
  final int piste;

  /// Position on [piste], -1 inside a piste drawn as an area.
  final int sample;
  final double walkSeconds;
  final double skiSeconds;

  /// Metres of the walk through unknown ground: along a road, or off piste.
  final double roughM;
}

/// A place to go to and the ways to arrive there.
class NetDestination {
  NetDestination(this._net, this.place, this.accesses, {this.onPiste = false});

  final SkiNetwork _net;
  final GeoPoint place;
  final List<NetAccess> accesses;

  /// Whether one has to arrive on certain pistes rather than on foot.
  final bool onPiste;

  /// Longer walks, for when [accesses] do not lead there.
  late final far = onPiste
      ? const <NetAccess>[]
      : accesses.isEmpty
          ? _net.farAccesses(place, leaving: false)
          : _net.valleyAccesses(place, leaving: false);
}

/// Seconds a relaxed skier takes for [metres] that fall by [downSlope] metres
/// per metre, with the short stops people make on the way.
double relaxedSkiSeconds(Difficulty difficulty, double metres, double downSlope) {
  const poling = 1.2, slow = 2.5, glides = 0.06;
  final full = switch (difficulty) {
    Difficulty.novice => 3.5,
    Difficulty.easy => 4.5,
    Difficulty.intermediate || Difficulty.unknown => 5.5,
    Difficulty.advanced => 4.5,
    Difficulty.expert => 3.5,
    Difficulty.extreme => 2.5,
    Difficulty.freeride => 3.0,
  };
  final speed = downSlope >= glides
      ? full
      : downSlope >= 0
          ? slow + (full - slow) * downSlope / glides
          : math.max(poling, slow + (slow - poling) * downSlope / 0.03);
  return metres / speed;
}

/// Lifts and pistes joined into one graph.
///
/// The map does not say what connects to what: pistes rarely share points with
/// lifts, and often not with each other. So pistes are cut into short samples
/// and joined where they come close enough to change from one to the other.
class SkiNetwork {
  SkiNetwork(this.map) {
    _placeStations();
    _samplePistes();
    _joinPistes();
    _joinLooseEnds();
    _joinStations();
    _fillAreas();
    _addSkiing();
    _addLifts();
  }

  final SkiMap map;

  /// Outgoing steps per node. Lift i has its bottom at node 2i, top at 2i + 1.
  final edges = <List<NetEdge>>[];

  static const _sampleM = 20.0;
  static const _touchM = 32.0;
  static const _snapM = 60.0;
  static const _stationM = 120.0;
  static const _maxClimbM = 5.0;

  int get nodeCount => edges.length;
  int bottomOf(int lift) => 2 * lift;
  int topOf(int lift) => 2 * lift + 1;

  // Nodes.
  final _nodePlace = <GeoPoint>[];
  final _nodeSample = <int>[];

  // Samples of all pistes, one piste after the other.
  final _place = <GeoPoint>[];
  final _piste = <int>[];
  final _seconds = <double>[];
  late final List<int> _first;
  late final List<Difficulty> _difficulty;
  late final List<bool> _flat;
  late final _sampleGrid = _PointGrid(_place);
  late final _stationGrid = _PointGrid(_nodePlace.sublist(0, 2 * map.lifts.length));

  final _nodeOfSample = <int, int>{};

  /// Per piste its samples that are nodes, in downhill order.
  late final List<List<int>> _junctions;
  final _areaNodes = <int, Set<int>>{};
  final _meetings = <({int sample, int a, int b})>[];

  /// Where two pistes come together or part, for finding junctions.
  final crossings = <int>[];

  /// What the piste takes, see [Piste.skiedAs], guessed from its steepness when
  /// the map does not say.
  Difficulty difficultyOf(int piste) => _difficulty[piste];

  int _last(int piste) => _first[piste + 1] - 1;

  // Building.

  int _addNode(GeoPoint place, int sample) {
    edges.add([]);
    _nodePlace.add(place);
    _nodeSample.add(sample);
    return edges.length - 1;
  }

  int _nodeAt(int sample) => _nodeOfSample[sample] ??= _addNode(_place[sample], sample);

  void _placeStations() {
    for (final lift in map.lifts) {
      _addNode(lift.bottom, -1);
      _addNode(lift.top, -1);
    }
  }

  void _samplePistes() {
    _first = [0];
    _difficulty = [];
    _flat = [];
    for (var p = 0; p < map.pistes.length; p++) {
      final piste = map.pistes[p];
      final start = _place.length;
      final line = piste.line;
      if (line.length > 1) {
        for (var i = 0; i + 1 < line.length; i++) {
          final a = line[i], b = line[i + 1];
          final steps = math.max(1, (distanceM(a, b) / _sampleM).ceil());
          for (var s = 0; s < steps; s++) {
            _place.add(s == 0 ? a : _between(a, b, s / steps));
          }
        }
        _place.add(line.last);
      }
      final end = _place.length;
      _piste.addAll(Iterable.generate(end - start, (_) => p));
      _first.add(end);
      _difficulty.add(_judge(piste, start, end));
      final range = _eleRange(start, end);
      _flat.add(!piste.isArea && range != null && range <= _maxClimbM);
      _timeSamples(p, start, end);
    }
  }

  static GeoPoint _between(GeoPoint a, GeoPoint b, double t) => GeoPoint(
        a.lat + (b.lat - a.lat) * t,
        a.lon + (b.lon - a.lon) * t,
        a.ele == null || b.ele == null ? null : a.ele! + (b.ele! - a.ele!) * t,
      );

  double? _eleRange(int start, int end) {
    double? low, high;
    for (var i = start; i < end; i++) {
      final ele = _place[i].ele;
      if (ele == null) continue;
      low = math.min(low ?? ele, ele);
      high = math.max(high ?? ele, ele);
    }
    return low == null ? null : high! - low;
  }

  Difficulty _judge(Piste piste, int start, int end) {
    if (piste.skiedAs != Difficulty.unknown) return piste.skiedAs;
    final range = _eleRange(start, end);
    if (range == null) return Difficulty.intermediate;
    // An outline goes down one side and up the other.
    final length = lineLengthM(piste.line) / (piste.isArea ? 2 : 1);
    final degrees = math.atan2(range, math.max(1, length)) * 180 / math.pi;
    return switch (degrees) {
      <= 7 => Difficulty.novice,
      <= 12 => Difficulty.easy,
      <= 18 => Difficulty.intermediate,
      <= 25 => Difficulty.advanced,
      _ => Difficulty.expert,
    };
  }

  void _timeSamples(int piste, int start, int end) {
    var seconds = 0.0;
    for (var i = start; i < end; i++) {
      if (i > start) {
        // Slope over about 100 m, as single steps carry the elevation model's noise.
        final a = _place[math.max(start, i - 3)], b = _place[math.min(end - 1, i + 2)];
        seconds += _skiSeconds(piste, distanceM(_place[i - 1], _place[i]),
            -_climb(a, b) / math.max(1, distanceM(a, b)));
      }
      _seconds.add(seconds);
    }
  }

  double _skiSeconds(int piste, double metres, double downSlope) =>
      relaxedSkiSeconds(_difficulty[piste], metres, downSlope);

  static double _climb(GeoPoint a, GeoPoint b) =>
      a.ele == null || b.ele == null ? 0 : b.ele! - a.ele!;

  /// Seconds to walk or skate from [a] to [b], null when it is too far up, or
  /// so far down that something steep must lie between.
  static double? _walk(GeoPoint a, GeoPoint b, {double maxClimbM = _maxClimbM}) {
    final metres = distanceM(a, b), climb = _climb(a, b);
    if (climb > maxClimbM || -climb > 0.5 * metres + 8) return null;
    return 3 + metres / 1.2 + math.max(0.0, climb) * 8;
  }

  void _link(int a, int b) {
    if (a == b) return;
    final seconds = _walk(_nodePlace[a], _nodePlace[b]);
    if (seconds != null) edges[a].add(NetEdge(NetEdgeKind.walk, b, -1, seconds));
  }

  void _joinPistes() {
    for (var p = 0; p < map.pistes.length; p++) {
      final touching = <int, List<({int here, int there, double metres})>>{};
      for (var i = _first[p]; i <= _last(p); i++) {
        final nearest = <int, ({int here, int there, double metres})>{};
        _sampleGrid.visit(_place[i], _touchM, (j, metres) {
          final other = _piste[j];
          if (other > p && metres < (nearest[other]?.metres ?? double.infinity)) {
            nearest[other] = (here: i, there: j, metres: metres);
          }
        });
        nearest.forEach((other, touch) => (touching[other] ??= []).add(touch));
      }
      touching.forEach((other, touches) => _joinPair(p, other, touches));
    }
    for (var p = 0; p < map.pistes.length; p++) {
      if (_first[p] > _last(p) || map.pistes[p].isArea) continue;
      for (final end in [_first[p], _last(p)]) {
        for (final area in _areasAround(_place[end])) {
          (_areaNodes[area] ??= {}).add(_nodeAt(end));
        }
      }
    }
  }

  /// Joins two pistes at both ends of every stretch they share, where they are
  /// closest, and every now and then between.
  void _joinPair(int a, int b, List<({int here, int there, double metres})> touches) {
    const everyM = 160.0;
    final aArea = map.pistes[a].isArea, bArea = map.pistes[b].isArea;
    void join(({int here, int there, double metres}) touch) {
      if (aArea || bArea) {
        final node = _nodeAt(aArea ? touch.there : touch.here);
        if (aArea) (_areaNodes[a] ??= {}).add(node);
        if (bArea) (_areaNodes[b] ??= {}).add(node);
      } else {
        final here = _nodeAt(touch.here), there = _nodeAt(touch.there);
        _link(here, there);
        _link(there, here);
      }
    }

    var from = 0;
    for (var i = 1; i <= touches.length; i++) {
      if (i < touches.length && touches[i].here - touches[i - 1].here <= 2) continue;
      final stretch = touches.sublist(from, i);
      final closest = stretch.reduce((x, y) => y.metres < x.metres ? y : x);
      final chosen = {stretch.first, stretch.last, closest};
      var since = stretch.first.here;
      for (final touch in stretch) {
        if ((touch.here - since) * _sampleM >= everyM) {
          chosen.add(touch);
          since = touch.here;
        }
      }
      chosen.forEach(join);
      for (final touch in {closest, stretch.first, stretch.last}) {
        _meetings.add((sample: touch.here, a: a, b: b));
      }
      if (!aArea && !bArea) _addCrossings(a, b, stretch, closest);
      from = i;
    }
  }

  void _addCrossings(int a, int b, List<({int here, int there, double metres})> stretch,
      ({int here, int there, double metres}) closest) {
    ({int here, int there, double metres})? nearest(
        Iterable<({int here, int there, double metres})> touches) =>
        touches.fold(null, (best, t) => best == null || t.metres < best.metres ? t : best);

    // One of them begins or ends on the other.
    final ends = [
      ?nearest(stretch.where((t) => t.there <= _first[b] + 1)),
      ?nearest(stretch.where((t) => t.there >= _last(b) - 1)),
      ?nearest(stretch.where((t) => t.here <= _first[a] + 1)),
      ?nearest(stretch.where((t) => t.here >= _last(a) - 1)),
    ];
    // They share the snow for a while: touching is where they are still apart.
    const sharedM = 200.0, onM = 12.0;
    final middle = stretch.length ~/ 2;
    final sides = (stretch.last.here - stretch.first.here) * _sampleM < sharedM
        ? [if (ends.isEmpty) closest]
        : [
            for (final side in [stretch.take(middle), stretch.reversed.take(middle)])
              side.where((t) => t.metres < onM).firstOrNull ?? side.first,
          ];
    for (final touch in ends.followedBy(sides)) {
      crossings.add(touch.here);
    }
  }

  /// A piste often ends a little before the next one starts.
  void _joinLooseEnds() {
    for (var p = 0; p < map.pistes.length; p++) {
      if (_first[p] > _last(p) || map.pistes[p].isArea) continue;
      final start = _first[p], end = _last(p);
      for (final radius in const [70.0, 150.0]) {
        final next = _closestPerPiste(_place[end], radius, leaving: true, except: p);
        for (final sample in next) {
          _link(_nodeAt(end), _nodeAt(sample));
          if (radius < 100) crossings.add(sample);
        }
        if (next.isNotEmpty) break;
      }
      for (final radius in const [70.0, 150.0]) {
        final previous = _closestPerPiste(_place[start], radius, leaving: false, except: p);
        for (final sample in previous) {
          _link(_nodeAt(sample), _nodeAt(start));
          if (radius < 100) crossings.add(sample);
        }
        if (previous.isNotEmpty) break;
      }
    }
  }

  /// For each piste around [place] the sample quickest to walk to ([leaving])
  /// or from, quickest first.
  List<int> _closestPerPiste(GeoPoint place, double radius,
      {required bool leaving, int except = -1, int max = 6}) {
    final best = <int, ({int sample, double seconds})>{};
    _sampleGrid.visit(place, radius, (j, _) {
      final piste = _piste[j];
      if (piste == except || map.pistes[piste].isArea) return;
      final seconds = leaving ? _walk(place, _place[j]) : _walk(_place[j], place);
      if (seconds != null && seconds < (best[piste]?.seconds ?? double.infinity)) {
        best[piste] = (sample: j, seconds: seconds);
      }
    });
    final sorted = best.values.toList()..sort((a, b) => a.seconds.compareTo(b.seconds));
    return [for (final b in sorted.take(max)) b.sample];
  }

  void _joinStations() {
    const farM = 250.0;
    for (var s = 0; s < 2 * map.lifts.length; s++) {
      final place = _nodePlace[s];
      for (final leaving in const [true, false]) {
        var samples = _closestPerPiste(place, _stationM, leaving: leaving, max: 20);
        if (samples.isEmpty) samples = _closestPerPiste(place, farM, leaving: leaving, max: 3);
        for (final sample in samples) {
          leaving ? _link(s, _nodeAt(sample)) : _link(_nodeAt(sample), s);
          // Getting on where the piste is closest may miss a branch just above.
          final top = _first[_piste[sample]];
          if (leaving && distanceM(place, _place[top]) <= _stationM) _link(s, _nodeAt(top));
        }
      }
      // The practice lifts of Stuben are 276 m from its cable car.
      _stationGrid.visit(place, 300, (other, _) => _link(s, other));
      for (final area in _areasAround(place, marginM: _snapM)) {
        (_areaNodes[area] ??= {}).add(s);
      }
    }
  }

  /// Pistes drawn as areas that contain [place] or end within [marginM] of it.
  Set<int> _areasAround(GeoPoint place, {double marginM = 25}) {
    final found = <int>{};
    for (final p in MapIndex.of(map).pistes.near(place, 1)) {
      if (map.pistes[p].isArea && insideRing(place, map.pistes[p].line)) found.add(p);
    }
    _sampleGrid.visit(place, marginM, (j, _) {
      if (map.pistes[_piste[j]].isArea) found.add(_piste[j]);
    });
    return found;
  }

  /// Seconds to ski straight across an area, null when it goes up or leaves the
  /// area. Slightly dear, so that routes follow the piste drawn through the area
  /// if there is one.
  double? _cross(int area, GeoPoint a, GeoPoint b) {
    final seconds = _crossSeconds(area, a, b);
    return seconds == null || _strays(area, a, b) ? null : seconds;
  }

  double? _crossSeconds(int area, GeoPoint a, GeoPoint b) {
    final metres = distanceM(a, b), climb = _climb(a, b);
    if (climb > (metres < 50 ? 3 : 1)) return null;
    return 4 +
        1.25 * _skiSeconds(area, metres, -climb / math.max(1, metres)) +
        math.max(0.0, climb) * 8;
  }

  /// Whether the straight line from [a] to [b] leads over ground outside of
  /// [area]: many are drawn around a bend, or with several arms.
  bool _strays(int area, GeoPoint a, GeoPoint b) {
    const stepM = 25.0;
    final metres = distanceM(a, b), cells = _areaCells[area] ??= _AreaCells(map.pistes[area].line);
    // The ends may lie beside the area, like a lift station.
    for (var at = _snapM; at < metres - _snapM; at += stepM) {
      if (!cells.covers(_between(a, b, at / metres))) return true;
    }
    return false;
  }

  final _areaCells = <int, _AreaCells>{};

  void _fillAreas() {
    _areaNodes.forEach((area, nodes) {
      for (final node in nodes) {
        for (final (to, seconds) in _nearestInArea(area, _nodePlace[node], leaving: true)) {
          if (to != node) edges[node].add(NetEdge(NetEdgeKind.ski, to, area, seconds));
        }
      }
    });
  }

  /// The closest nodes of [area] below [place] ([leaving]) or above it. Those
  /// further away are reached through them.
  List<(int, double)> _nearestInArea(int area, GeoPoint place, {required bool leaving}) {
    final below = <(int, double)>[];
    for (final node in _areaNodes[area] ?? const <int>{}) {
      final other = _nodePlace[node];
      final seconds =
          leaving ? _crossSeconds(area, place, other) : _crossSeconds(area, other, place);
      if (seconds != null) below.add((node, seconds));
    }
    below.sort((a, b) => a.$2.compareTo(b.$2));
    return below.where((n) => !_strays(area, place, _nodePlace[n.$1])).take(16).toList();
  }

  void _addSkiing() {
    // The ends count as junctions even if nothing joins there: one can ski to them.
    for (var p = 0; p < map.pistes.length; p++) {
      if (_first[p] > _last(p) || map.pistes[p].isArea) continue;
      _nodeAt(_first[p]);
      _nodeAt(_last(p));
    }
    _junctions = List.generate(map.pistes.length, (_) => []);
    for (final sample in _nodeOfSample.keys.toList()..sort()) {
      _junctions[_piste[sample]].add(sample);
    }
    for (var p = 0; p < _junctions.length; p++) {
      if (map.pistes[p].isArea) continue;
      final junctions = _junctions[p];
      for (var i = 0; i + 1 < junctions.length; i++) {
        final a = junctions[i], b = junctions[i + 1];
        final from = _nodeOfSample[a]!, to = _nodeOfSample[b]!;
        final seconds = _seconds[b] - _seconds[a];
        edges[from].add(NetEdge(NetEdgeKind.ski, to, p, seconds));
        if (_flat[p]) edges[to].add(NetEdge(NetEdgeKind.ski, from, p, seconds * 1.5));
      }
    }
  }

  void _addLifts() {
    for (var i = 0; i < map.lifts.length; i++) {
      edges[bottomOf(i)].add(NetEdge(NetEdgeKind.lift, topOf(i), i, 0));
      if (map.lifts[i].twoWay) edges[topOf(i)].add(NetEdge(NetEdgeKind.lift, bottomOf(i), i, 0));
    }
  }

  // Getting on and off.

  /// [p] with the height of the ground there; phones are often 50 m wrong.
  GeoPoint grounded(GeoPoint p) {
    var nearest = _snapM;
    double? ele;
    void look(GeoPoint place, double metres) {
      if (metres < nearest && place.ele != null) {
        nearest = metres;
        ele = place.ele;
      }
    }

    _sampleGrid.visit(p, _snapM, (j, metres) => look(_place[j], metres));
    _stationGrid.visit(p, _snapM, (s, metres) => look(_nodePlace[s], metres));
    return GeoPoint(p.lat, p.lon, ele ?? p.ele);
  }

  /// How someone standing at [from] can start. Looks a little further when
  /// nothing close by is [usable].
  List<NetAccess> accessFrom(GeoPoint from, {bool Function(NetAccess)? usable}) {
    final found = _accesses(grounded(from), leaving: true, usable: usable);
    if (found.isNotEmpty || from.ele == null) return found;
    // Off the pistes nothing corrects the phone's height, so try without it.
    return _accesses(GeoPoint(from.lat, from.lon), leaving: true, farthestM: 150);
  }

  /// How to arrive at [to].
  NetDestination accessTo(GeoPoint to) {
    final place = grounded(to);
    return NetDestination(this, place, _accesses(place, leaving: false, farthestM: 400));
  }

  /// How to arrive at [to] on one of [pistes], null when it is on none of them.
  NetDestination? accessOn(Iterable<int> pistes, GeoPoint to) {
    final place = grounded(to);
    final accesses = [
      for (final piste in pistes)
        if (map.pistes[piste].isArea)
          ..._inArea(piste, place, leaving: false)
        else if (closestOn(piste, place) case (:final sample, :final metres)
            when metres <= _touchM)
          ..._onPiste(place, sample, leaving: false, roughSeconds: metres / 1.2),
    ];
    return accesses.isEmpty ? null : NetDestination(this, place, accesses, onPiste: true);
  }

  /// Getting to or from [place] inside [area].
  Iterable<NetAccess> _inArea(int area, GeoPoint place, {required bool leaving}) sync* {
    yield NetAccess(place: place, piste: area);
    for (final (node, seconds) in _nearestInArea(area, place, leaving: leaving)) {
      yield NetAccess(place: place, node: node, piste: area, skiSeconds: seconds);
    }
  }

  List<NetAccess> _accesses(GeoPoint place,
      {required bool leaving, double farthestM = 1000, bool Function(NetAccess)? usable}) {
    var found = <NetAccess>[];
    for (final radius in const [_snapM, 150.0, 400.0, 1000.0]) {
      if (radius > farthestM || (radius > 150 && found.isNotEmpty)) break;
      found = <NetAccess>[];
      for (final sample in _closestPerPiste(place, radius, leaving: leaving, max: 8)) {
        found.addAll(_onPiste(place, sample, leaving: leaving));
      }
      _stationGrid.visit(place, math.max(radius, _stationM), (s, _) {
        final walk = leaving ? _walk(place, _nodePlace[s]) : _walk(_nodePlace[s], place);
        if (walk != null) found.add(NetAccess(place: _nodePlace[s], node: s, walkSeconds: walk));
      });
      for (final area in _areasAround(place)) {
        found.addAll(_inArea(area, place, leaving: leaving));
      }
      if (found.any(usable ?? (_) => true)) break;
    }
    return found;
  }

  /// Walks between [place] and everything within [radiusM], through whatever
  /// lies between: for a hut, a village or deep snow away from the pistes.
  List<NetAccess> farAccesses(GeoPoint place, {required bool leaving, double radiusM = 2000}) {
    final closest = <int, ({int sample, double seconds})>{};
    _sampleGrid.visit(place, radiusM, (j, _) {
      final seconds = _roughWalk(place, _place[j], leaving: leaving);
      if (seconds != null && seconds < (closest[_piste[j]]?.seconds ?? double.infinity)) {
        closest[_piste[j]] = (sample: j, seconds: seconds);
      }
    });
    return [
      for (final MapEntry(key: piste, value: (:sample, :seconds)) in closest.entries)
        if (map.pistes[piste].isArea)
          for (final (node, ski) in _nearestInArea(piste, _place[sample], leaving: leaving))
            NetAccess(
                place: _place[sample],
                node: node,
                piste: piste,
                walkSeconds: seconds,
                skiSeconds: ski,
                roughM: distanceM(place, _place[sample]))
        else
          ..._onPiste(place, sample, leaving: leaving, roughSeconds: seconds),
      ..._walksToStations(place, radiusM, leaving: leaving),
    ];
  }

  /// Walks along the valley floor between [place] and the lifts there.
  List<NetAccess> valleyAccesses(GeoPoint place, {required bool leaving}) =>
      _walksToStations(place, 1000, leaving: leaving, maxHeightM: 40).toList();

  Iterable<NetAccess> _walksToStations(GeoPoint place, double radiusM,
      {required bool leaving, double maxHeightM = double.infinity}) {
    final found = <NetAccess>[];
    _stationGrid.visit(place, radiusM, (s, metres) {
      final station = _nodePlace[s];
      final seconds = _roughWalk(place, station, leaving: leaving);
      if (seconds == null || _climb(place, station).abs() > maxHeightM) return;
      found.add(NetAccess(place: station, node: s, walkSeconds: seconds, roughM: metres));
    });
    return found;
  }

  /// Seconds on foot, with a detour, between [here] and [there], null when it
  /// is too far up.
  static double? _roughWalk(GeoPoint here, GeoPoint there, {required bool leaving}) {
    final climb = leaving ? _climb(here, there) : _climb(there, here);
    return climb > 200 ? null : 1.3 * distanceM(here, there) / 1.2 + math.max(0.0, climb) * 8;
  }

  /// Seconds to walk to [to] when both places lie on the same level.
  double? valleyWalkSeconds(GeoPoint from, GeoPoint to) =>
      distanceM(from, to) > 1000 || _climb(grounded(from), to).abs() > 40
          ? null
          : _roughWalk(grounded(from), to, leaving: true);

  /// Whether [place] is as low as the lowest lifts around, as a village is.
  bool isAtBottom(GeoPoint place) {
    final ele = grounded(place).ele;
    if (ele == null) return false;
    var lowest = double.infinity;
    _stationGrid.visit(place, 4000, (s, _) {
      lowest = math.min(lowest, _nodePlace[s].ele ?? double.infinity);
    });
    return lowest.isFinite && ele - lowest <= 40;
  }

  Iterable<NetAccess> _onPiste(GeoPoint place, int sample,
      {required bool leaving, double? roughSeconds}) sync* {
    final piste = _piste[sample];
    // Within this distance a position is as good as on the piste.
    const onM = 25.0;
    final metres = distanceM(place, _place[sample]);
    final walk = metres <= onM
        ? metres / 10
        : roughSeconds ??
            (leaving ? _walk(place, _place[sample]) : _walk(_place[sample], place))!;

    final junctions = _junctions[piste];
    var after = 0;
    while (after < junctions.length && junctions[after] < sample) {
      after++;
    }
    final before = after < junctions.length && junctions[after] == sample ? after : after - 1;
    NetAccess via(int? junction, {double factor = 1}) => NetAccess(
          place: _place[sample],
          node: junction == null ? null : _nodeOfSample[junction],
          piste: piste,
          sample: sample,
          walkSeconds: walk,
          roughM: roughSeconds == null ? 0 : metres,
          skiSeconds: junction == null ? 0 : (_seconds[junction] - _seconds[sample]).abs() * factor,
        );
    final below = after < junctions.length ? junctions[after] : null;
    final above = before >= 0 ? junctions[before] : null;
    yield via(leaving ? below : above);
    if (_flat[piste]) yield via(leaving ? above : below, factor: 1.5);
  }

  /// Seconds to ski from [start] to [goal] without leaving their piste.
  double? directSkiSeconds(NetAccess start, NetAccess goal) {
    if (start.piste < 0 || start.piste != goal.piste) return null;
    if (map.pistes[start.piste].isArea) return _cross(start.piste, start.place, goal.place);
    return start.sample <= goal.sample ? _seconds[goal.sample] - _seconds[start.sample] : null;
  }

  /// Seconds to simply walk over when [to] is close.
  double? directWalkSeconds(GeoPoint from, GeoPoint to) =>
      distanceM(from, to) > _stationM ? null : _walk(grounded(from), to);

  // Planning along pistes. A sample is a place on a piste, numbered downhill.

  late final _pisteById = {for (var p = 0; p < map.pistes.length; p++) map.pistes[p].id: p};
  late final _liftById = {for (var i = 0; i < map.lifts.length; i++) map.lifts[i].id: i};

  int? pisteIndex(String id) => _pisteById[id];
  int? liftIndex(String id) => _liftById[id];

  // The samples of a piste, one after the other downhill.
  int firstSampleOf(int piste) => _first[piste];
  int lastSampleOf(int piste) => _last(piste);
  GeoPoint placeOfSample(int sample) => _place[sample];

  /// The pistes within [radiusM] of [p] that are no areas, with their closest sample.
  Map<int, int> pistesNear(GeoPoint p, double radiusM) {
    final nearest = <int, ({int sample, double metres})>{};
    _sampleGrid.visit(p, radiusM, (j, metres) {
      final piste = _piste[j];
      if (!map.pistes[piste].isArea && metres < (nearest[piste]?.metres ?? double.infinity)) {
        nearest[piste] = (sample: j, metres: metres);
      }
    });
    return nearest.map((piste, near) => MapEntry(piste, near.sample));
  }

  bool isNearStation(GeoPoint p, double radiusM) {
    var isNear = false;
    _stationGrid.visit(p, radiusM, (_, _) => isNear = true);
    return isNear;
  }

  /// Whether a piste is level, so that people go both ways.
  bool isFlat(int piste) => _flat[piste];

  GeoPoint placeOf(int node) => _nodePlace[node];

  /// The piste of [node], null for a lift station.
  int? pisteOf(int node) => _nodeSample[node] < 0 ? null : _piste[_nodeSample[node]];
  int sampleOf(int node) => _nodeSample[node];
  int nodeOf(int sample) => _nodeOfSample[sample]!;

  /// Samples of [piste] where one can get on or off, including both ends.
  List<int> junctionsOf(int piste) => _junctions[piste];

  /// The place on [piste] closest to [p].
  ({int sample, double metres})? closestOn(int piste, GeoPoint p) {
    ({int sample, double metres})? best;
    for (var i = _first[piste]; i <= _last(piste); i++) {
      final metres = distanceM(p, _place[i]);
      if (metres < (best?.metres ?? double.infinity)) best = (sample: i, metres: metres);
    }
    return best;
  }

  /// Seconds a relaxed skier takes between two samples of the same piste.
  double skiSecondsBetween(int from, int to) =>
      (_seconds[to] - _seconds[from]).abs() * (to < from ? 1.5 : 1);

  /// Nodes from which people get into or out of [area].
  Iterable<int> nodesOfArea(int area) => _areaNodes[area] ?? const [];

  late final Map<int, List<int>> _areasOfNode = () {
    final areas = <int, List<int>>{};
    _areaNodes.forEach((area, nodes) {
      for (final node in nodes) {
        (areas[node] ??= []).add(area);
      }
    });
    return areas;
  }();

  Iterable<int> areasAt(int node) => _areasOfNode[node] ?? const [];

  /// Seconds to ski across [area] between two of its nodes, null when it goes up.
  double? crossSeconds(int area, int from, int to) =>
      _cross(area, _nodePlace[from], _nodePlace[to]);

  /// Whether a lift can be reached from a node without riding one first.
  late final List<bool> leadsToLift = () {
    final back = List.generate(nodeCount, (_) => <int>[]);
    for (var from = 0; from < nodeCount; from++) {
      for (final edge in edges[from]) {
        if (edge.kind != NetEdgeKind.lift) back[edge.to].add(from);
      }
    }
    final leads = List.filled(nodeCount, false);
    final open = [for (var i = 0; i < map.lifts.length; i++) bottomOf(i)];
    while (open.isNotEmpty) {
      final node = open.removeLast();
      if (leads[node]) continue;
      leads[node] = true;
      open.addAll(back[node]);
    }
    return leads;
  }();

  // Drawing.

  /// The line of a piste between two of its samples.
  List<GeoPoint> lineBetween(int from, int to) => from <= to
      ? _place.sublist(from, to + 1)
      : _place.sublist(to, from + 1).reversed.toList();

  List<GeoPoint> directLine(NetAccess start, NetAccess goal) =>
      _pisteLine(start.piste, start.place, start.sample, goal.place, goal.sample);

  /// The skied part of [access], towards its node or, if [arriving], from it.
  List<GeoPoint> accessLine(NetAccess access, {required bool arriving}) {
    final node = access.node!;
    if (access.piste < 0) return [access.place];
    final line = _pisteLine(
        access.piste, access.place, access.sample, _nodePlace[node], _nodeSample[node]);
    return arriving ? line.reversed.toList() : line;
  }

  List<GeoPoint> lineOf(int from, NetEdge edge) => switch (edge.kind) {
        NetEdgeKind.walk => [_nodePlace[from], _nodePlace[edge.to]],
        NetEdgeKind.lift => from == bottomOf(edge.feature)
            ? map.lifts[edge.feature].line
            : map.lifts[edge.feature].line.reversed.toList(),
        NetEdgeKind.ski => _pisteLine(edge.feature, _nodePlace[from], _nodeSample[from],
            _nodePlace[edge.to], _nodeSample[edge.to]),
      };

  List<GeoPoint> _pisteLine(int piste, GeoPoint a, int from, GeoPoint b, int to) {
    return map.pistes[piste].isArea ? [a, b] : lineBetween(from, to);
  }

  /// The named piste that runs through [area] along [line]. Areas often have no
  /// name of their own.
  Piste nameArea(int area, List<GeoPoint> line, bool Function(int piste) allowed) {
    final piste = map.pistes[area];
    if (piste.label != null || lineLengthM(line) == 0) return piste;
    const stepM = 30.0;
    final votes = <int, int>{};
    var asked = 0;
    for (var i = 0; i + 1 < line.length; i++) {
      final steps = math.max(1, (distanceM(line[i], line[i + 1]) / stepM).ceil());
      for (var s = 0; s < steps; s++) {
        asked++;
        final near = <int>{};
        _sampleGrid.visit(_between(line[i], line[i + 1], (s + 0.5) / steps), 45, (j, _) {
          final p = _piste[j];
          if (!map.pistes[p].isArea && map.pistes[p].label != null && allowed(p)) near.add(p);
        });
        for (final p in near) {
          votes[p] = (votes[p] ?? 0) + 1;
        }
      }
    }
    if (votes.isEmpty) return piste;
    final winner = votes.entries.reduce((a, b) => b.value > a.value ? b : a);
    return winner.value * 3 >= asked ? map.pistes[winner.key] : piste;
  }

  /// Where pistes with different names meet. Pairs that meet in several places
  /// or run side by side are left out: nobody would know which place is meant.
  Iterable<({GeoPoint place, Piste a, Piste b})> junctions() sync* {
    const onePlaceM = 150.0;
    final byNames = <String, List<({int sample, int a, int b})>>{};
    for (final m in _meetings) {
      final a = map.pistes[m.a].label, b = map.pistes[m.b].label;
      if (a == null || b == null || a == b) continue;
      // Several routes on one slope give it a list of names; no sign says that.
      if (a.contains(',') || b.contains(',')) continue;
      (byNames[a.compareTo(b) < 0 ? '$a\n$b' : '$b\n$a'] ??= []).add(m);
    }
    for (final meetings in byNames.values) {
      final m = meetings.first;
      if (meetings.any((o) => distanceM(_place[o.sample], _place[m.sample]) > onePlaceM)) continue;
      yield (place: _place[m.sample], a: map.pistes[m.a], b: map.pistes[m.b]);
    }
  }
}

extension PisteLabel on Piste {
  /// What the signs call it, null when unknown.
  String? get label => name ?? ref;
}

/// The ground inside an outline and a little beside it, as squares: asking the
/// outline itself takes far too long for areas that span a whole ski resort.
class _AreaCells {
  _AreaCells(List<GeoPoint> ring)
      : _lonDeg = _latDeg / math.max(0.05, math.cos(ring.first.lat * math.pi / 180)) {
    final sides = <int, List<double>>{};
    for (var i = 0; i < ring.length; i++) {
      final a = ring[i], b = ring[(i + 1) % ring.length];
      final steps = (distanceM(a, b) / 15).ceil();
      for (var s = 0; s <= steps; s++) {
        final at = SkiNetwork._between(a, b, s / math.max(1, steps));
        final row = _row(at.lat), column = _column(at.lon);
        for (var y = row - 1; y <= row + 1; y++) {
          for (var x = column - 1; x <= column + 1; x++) {
            _cells.add(_key(y, x));
          }
        }
      }
      // Where the middle of each row of squares crosses the outline.
      final low = math.min(a.lat, b.lat) / _latDeg - 0.5;
      final high = math.max(a.lat, b.lat) / _latDeg - 0.5;
      for (var row = low.ceil(); row < high; row++) {
        final t = ((row + 0.5) * _latDeg - a.lat) / (b.lat - a.lat);
        (sides[row] ??= []).add(a.lon + (b.lon - a.lon) * t);
      }
    }
    sides.forEach((row, lons) {
      lons.sort();
      for (var i = 0; i + 1 < lons.length; i += 2) {
        for (var x = _column(lons[i]); x <= _column(lons[i + 1]); x++) {
          _cells.add(_key(row, x));
        }
      }
    });
  }

  // About 25 m.
  static const _latDeg = 0.000225;
  final double _lonDeg;
  final _cells = <int>{};

  int _row(double lat) => (lat / _latDeg).floor();
  int _column(double lon) => (lon / _lonDeg).floor();
  static int _key(int row, int column) => row * (1 << 22) + column;

  bool covers(GeoPoint p) => _cells.contains(_key(_row(p.lat), _column(p.lon)));
}

/// Finds points within some metres of a place.
class _PointGrid {
  _PointGrid(this._points) {
    for (var i = 0; i < _points.length; i++) {
      (_cells[_key(_row(_points[i].lat), _column(_points[i].lon))] ??= []).add(i);
    }
  }

  static const _mPerDeg = earthRadiusM * math.pi / 180;
  // About 55 m north to south.
  static const _cellDeg = 0.0005;

  final List<GeoPoint> _points;
  final _cells = <int, List<int>>{};

  static int _row(double lat) => (lat / _cellDeg).floor();
  static int _column(double lon) => (lon / _cellDeg).floor();
  static int _key(int row, int column) => row * (1 << 21) + column;

  void visit(GeoPoint p, double radiusM, void Function(int index, double metres) found) {
    final cosLat = math.cos(p.lat * math.pi / 180);
    final dLat = radiusM / _mPerDeg, dLon = dLat / math.max(0.05, cosLat);
    for (var row = _row(p.lat - dLat); row <= _row(p.lat + dLat); row++) {
      for (var column = _column(p.lon - dLon); column <= _column(p.lon + dLon); column++) {
        for (final i in _cells[_key(row, column)] ?? const <int>[]) {
          final dy = (_points[i].lat - p.lat) * _mPerDeg;
          final dx = (_points[i].lon - p.lon) * _mPerDeg * cosLat;
          final metres = math.sqrt(dx * dx + dy * dy);
          if (metres <= radiusM) found(i, metres);
        }
      }
    }
  }
}
