import 'package:ski_core/ski_core.dart';

import 'convert.dart';

/// Puts funiculars and railways together again.
///
/// Mappers cut rails at every bridge, tunnel and switch, so that one ride
/// arrives as up to twenty lifts. As pieces they are too short to be recognized
/// on a recorded day, and a route would wait for the next train at each cut.
///
/// Pieces of the same name and number that touch become one line between the two
/// ends farthest from each other. That takes one side of a passing loop and
/// leaves out sidings.
List<Lift> joinRails(List<Lift> pieces) {
  final byName = <(LiftType, String?, String?), List<Lift>>{};
  for (final piece in pieces) {
    (byName[(piece.type, piece.name, piece.ref)] ??= []).add(piece);
  }
  return [for (final same in byName.values) ..._touching(same).map(_join)];
}

typedef _Node = (double lat, double lon);

_Node _node(GeoPoint p) => (p.lat, p.lon);

List<List<Lift>> _touching(List<Lift> pieces) {
  final at = <_Node, List<Lift>>{};
  for (final piece in pieces) {
    for (final p in piece.line) {
      (at[_node(p)] ??= []).add(piece);
    }
  }
  final seen = <Lift>{}, groups = <List<Lift>>[];
  for (final piece in pieces) {
    if (!seen.add(piece)) continue;
    final group = [piece];
    for (var i = 0; i < group.length; i++) {
      for (final p in group[i].line) {
        group.addAll(at[_node(p)]!.where(seen.add));
      }
    }
    groups.add(group);
  }
  return groups;
}

Lift _join(List<Lift> pieces) {
  if (pieces.length == 1) return pieces.single;
  final next = <_Node, List<GeoPoint>>{};
  for (final piece in pieces) {
    for (var i = 1; i < piece.line.length; i++) {
      final a = piece.line[i - 1], b = piece.line[i];
      (next[_node(a)] ??= []).add(b);
      (next[_node(b)] ??= []).add(a);
    }
  }
  final end = _wayToFarthest(next, pieces.first.bottom).last;
  var line = _wayToFarthest(next, end);
  if ((line.last.ele ?? 0) < (line.first.ele ?? 0)) line = line.reversed.toList();

  // The tags are repeated on the pieces, a time is that of the whole ride.
  // Where it was dropped the piece was too short for it.
  int? tagged(int? Function(Lift) tag) => pieces.map(tag).nonNulls.firstOrNull;
  final first = pieces.reduce((a, b) => _idNumber(a) <= _idNumber(b) ? a : b);
  return Lift(
    id: first.id,
    type: first.type,
    line: line,
    name: first.name,
    ref: first.ref,
    durationS: plausibleDuration(tagged((p) => p.durationS), line),
    capacityPerHour: tagged((p) => p.capacityPerHour),
    occupancy: tagged((p) => p.occupancy),
    twoWay: pieces.any((p) => p.twoWay),
    areaIds: {for (final p in pieces) ...p.areaIds}.toList(),
  );
}

/// The lowest number, as in [stableId]: old pieces keep theirs when one is cut.
int _idNumber(Lift lift) => int.tryParse(lift.id.substring(1)) ?? 0;

/// The shortest way along the rails to the point farthest from [start].
List<GeoPoint> _wayToFarthest(Map<_Node, List<GeoPoint>> next, GeoPoint start) {
  final metres = {_node(start): 0.0}, before = <_Node, GeoPoint>{};
  final open = [start], done = <_Node>{};
  var farthest = start;
  while (open.isNotEmpty) {
    final p = open.reduce((a, b) => metres[_node(a)]! <= metres[_node(b)]! ? a : b);
    open.removeWhere((q) => _node(q) == _node(p));
    done.add(_node(p));
    farthest = p;
    for (final q in next[_node(p)]!) {
      final m = metres[_node(p)]! + distanceM(p, q);
      if (done.contains(_node(q)) || m >= (metres[_node(q)] ?? double.infinity)) continue;
      metres[_node(q)] = m;
      before[_node(q)] = p;
      open.add(q);
    }
  }
  final way = [farthest];
  while (_node(way.last) != _node(start)) {
    way.add(before[_node(way.last)]!);
  }
  return way.reversed.toList();
}
