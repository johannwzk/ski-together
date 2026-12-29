import 'dart:math' as math;

import 'geo.dart';
import 'ski_map.dart';

/// How lines are drawn on a map. Nothing here may be used to measure: lengths,
/// matching and steepness belong to the true points.

/// A line as it is drawn. [alongM] is how far each of its points is along the
/// true line.
typedef DrawnLine = ({List<GeoPoint> points, List<double> alongM});

/// How far from a corner a line begins to bend. Longer stretches are straight in
/// between, as they are on the slope.
const _bendM = 90.0;

/// How far a bend may swing out, and how far it may then be cut.
const _swingM = 8.0;
const _cutM = 4.0;

/// Kinks shorter than about twice this disappear.
const _smoothM = 14.0;

/// All pistes of an area with their corners rounded, see [roundedLine]. Where
/// they meet each other or one of the [stations], they still do so exactly.
List<DrawnLine> roundedLines(
  List<List<GeoPoint>> lines, {
  Iterable<GeoPoint> stations = const [],
}) {
  // Heights may differ where two lines meet.
  GeoPoint level(GeoPoint p) => GeoPoint(p.lat, p.lon);
  final flat = [for (final line in lines) [for (final p in line) level(p)]];
  final uses = <GeoPoint, int>{};
  for (final line in flat) {
    for (final p in line.toSet()) {
      uses[p] = (uses[p] ?? 0) + 1;
    }
  }
  final ends = {
    for (final p in stations) level(p),
    for (final line in flat)
      if (line.isNotEmpty) ...[line.first, line.last],
  };
  DrawnLine draw(List<GeoPoint> line) {
    final met = _withEnds(line, ends);
    return roundedLine(met, fixed: {
      for (final p in met)
        if (ends.contains(p) || uses[p]! > 1) p,
    });
  }

  return [for (final line in flat) draw(line)];
}

/// [line] with those of [ends] as points of their own that touch it in between.
List<GeoPoint> _withEnds(List<GeoPoint> line, Set<GeoPoint> ends) {
  if (line.length < 2) return line;
  const near = 1.0, nearDeg = 2e-5;
  final south = line.map((p) => p.lat).reduce(math.min) - nearDeg;
  final north = line.map((p) => p.lat).reduce(math.max) + nearDeg;
  final west = line.map((p) => p.lon).reduce(math.min) - nearDeg;
  final east = line.map((p) => p.lon).reduce(math.max) + nearDeg;
  final own = line.toSet();
  final touching = <({double alongM, GeoPoint point})>[
    for (final p in ends)
      if (p.lat > south && p.lat < north && p.lon > west && p.lon < east && !own.contains(p))
        if (projectOnLine(p, line) case final at? when at.distanceM < near)
          (alongM: at.alongM, point: p),
  ]..sort((a, b) => a.alongM.compareTo(b.alongM));
  if (touching.isEmpty) return line;
  final out = <GeoPoint>[];
  var next = 0, metres = 0.0;
  for (final (i, p) in line.indexed) {
    if (i > 0) metres += distanceM(line[i - 1], p);
    while (next < touching.length && touching[next].alongM < metres) {
      out.add(touching[next++].point);
    }
    out.add(p);
  }
  return out;
}

/// [line] with its corners rounded and small kinks smoothed. It leaves the true
/// line by a few metres at most and goes exactly through its ends and through
/// the points in [fixed].
DrawnLine roundedLine(List<GeoPoint> line, {Set<GeoPoint> fixed = const {}}) {
  final p = [
    for (final (i, q) in line.indexed)
      if (i == 0 || q != line[i - 1]) q,
  ];
  if (p.length < 3) {
    return (points: p, alongM: [if (p.isNotEmpty) 0, if (p.length > 1) distanceM(p[0], p[1])]);
  }
  final flat = _Flat(p.first);
  final bent = _bent([for (final q in p) flat.of(q)], closed: p.first == p.last);
  final corners = {for (final (i, q) in p.indexed) bent.corner[i]: q};
  final smooth = _smoothed(bent.at, {
    0,
    bent.at.length - 1,
    for (final MapEntry(key: i, value: q) in corners.entries)
      if (fixed.contains(q)) i,
  });
  final kept = _withoutNeedless(smooth, {
    for (final MapEntry(key: i, value: q) in corners.entries)
      if (fixed.contains(q)) i,
  });
  return (
    points: [
      for (final i in kept)
        i == 0
            ? p.first
            : i == smooth.length - 1
            ? p.last
            : fixed.contains(corners[i])
            ? corners[i]!
            : flat.back(smooth[i]),
    ],
    alongM: [for (final i in kept) bent.alongM[i]],
  );
}

/// A curve through all points of [xy], swinging to the outside of its bends.
/// [corner] says where in it each of them is.
({List<_Xy> at, List<double> alongM, List<int> corner}) _bent(
  List<_Xy> xy, {
  required bool closed,
}) {
  final directions = [
    for (var i = 0; i < xy.length; i++)
      if (i > 0 && i + 1 < xy.length)
        _direction(xy[i - 1], xy[i], xy[i + 1])
      else if (closed)
        _direction(xy[xy.length - 2], xy.first, xy[1])
      else
        null,
  ];
  final at = [xy.first], alongM = [0.0], corner = [0];
  void add(_Xy q, double metres) {
    at.add(q);
    alongM.add(metres);
  }

  /// Bends from [a] in direction [out] to [b] in direction [back].
  void bend(_Xy a, _Xy? out, _Xy b, _Xy? back, double fromM) {
    final piece = b - a, length = piece.length;
    _Xy handle(_Xy? direction) {
      final handle = (direction ?? piece * (1 / length)) * (length / 3);
      // A curve leaves its base by at most 3/4 of its handles.
      final swing = handle.across(piece).abs() * 0.75;
      return swing <= _swingM ? handle : handle * (_swingM / swing);
    }

    final h1 = handle(out), h2 = handle(back);
    final cuts = (length / 7).ceil();
    for (var c = 1; c < cuts; c++) {
      final t = c / cuts, s = 1 - t;
      add(
        a * (s * s * s) + (a + h1) * (3 * s * s * t) + (b - h2) * (3 * s * t * t) + b * (t * t * t),
        fromM + length * t,
      );
    }
  }

  var start = 0.0;
  for (var i = 0; i + 1 < xy.length; i++) {
    final a = xy[i], b = xy[i + 1], length = (b - a).length;
    if (length < 2 * _bendM) {
      bend(a, directions[i], b, directions[i + 1], start);
    } else {
      final along = (b - a) * (1 / length);
      final first = a + along * _bendM, last = b - along * _bendM;
      bend(a, directions[i], first, along, start);
      add(first, start + _bendM);
      add(last, start + length - _bendM);
      bend(last, along, b, directions[i + 1], start + length - _bendM);
    }
    add(b, start += length);
    corner.add(at.length - 1);
  }
  return (at: at, alongM: alongM, corner: corner);
}

/// Each point moved to the middle of its surroundings, except those in [fixed].
List<_Xy> _smoothed(List<_Xy> line, Set<int> fixed) {
  final metres = [0.0];
  for (var i = 1; i < line.length; i++) {
    metres.add(metres.last + (line[i] - line[i - 1]).length);
  }
  final stops = fixed.toList()..sort();
  const reach = 2.5 * _smoothM;
  final out = <_Xy>[];
  var next = 0;
  for (var i = 0; i < line.length; i++) {
    while (stops[next] < i) {
      next++;
    }
    final here = metres[i];
    final free = math.min(
      metres[stops[next]] - here,
      next == 0 ? 0.0 : here - metres[stops[next - 1]],
    );
    if (free <= 0) {
      out.add(line[i]);
      continue;
    }
    // Even around each point, or lines would shrink towards their ends.
    final wide = math.min(reach, free);
    var sum = const _Xy(0, 0), weight = 0.0;
    void take(int j) {
      final off = metres[j] - here;
      if (off.abs() > wide) return;
      final share = (metres[math.min(j + 1, line.length - 1)] - metres[math.max(j - 1, 0)]) / 2;
      final w = share * math.exp(-off * off / (2 * _smoothM * _smoothM));
      sum += line[j] * w;
      weight += w;
    }

    take(i);
    for (var j = i - 1; j >= 0 && here - metres[j] <= wide; j--) {
      take(j);
    }
    for (var j = i + 1; j < line.length && metres[j] - here <= wide; j++) {
      take(j);
    }
    final move = sum * (1 / weight) - line[i], off = move.length;
    out.add(line[i] + (off <= _cutM ? move : move * (_cutM / off)));
  }
  return out;
}

/// Indexes of the points needed to draw [line] within a hand's breadth.
List<int> _withoutNeedless(List<_Xy> line, Set<int> needed) {
  const fine = 0.4;
  final keep = {0, line.length - 1, ...needed};
  final open = keep.toList()..sort();
  final pairs = [for (var i = 0; i + 1 < open.length; i++) (open[i], open[i + 1])];
  while (pairs.isNotEmpty) {
    final (from, to) = pairs.removeLast();
    final base = line[to] - line[from];
    var most = fine, at = -1;
    for (var i = from + 1; i < to; i++) {
      final from0 = line[i] - line[from];
      final off = base.length < 0.01 ? from0.length : from0.across(base).abs();
      if (off > most) (most, at) = (off, i);
    }
    if (at < 0) continue;
    keep.add(at);
    pairs
      ..add((from, at))
      ..add((at, to));
  }
  return keep.toList()..sort();
}

/// Which way a line passes through [b], closer to the shorter side.
_Xy? _direction(_Xy a, _Xy b, _Xy c) {
  final before = b - a, after = c - b;
  final l1 = before.length, l2 = after.length;
  final sum = before * (math.min(l2, _bendM) / l1) + after * (math.min(l1, _bendM) / l2);
  // Straight back again: a corner, whatever one does.
  return sum.length < 0.01 ? null : sum * (1 / sum.length);
}

/// Straight bases for a name beside a winding [line], longest first, each with
/// the line below it (north is up). Letters on them can never collide.
List<List<GeoPoint>> labelBases(List<GeoPoint> line, {double minM = 90}) {
  if (line.length < 2) return const [];
  final flat = _Flat(line.first);
  final xy = [for (final q in line) flat.of(q)];
  final out = <({double length, List<GeoPoint> base})>[];

  void search(int from, int to) {
    var best = 0.0, first = 0, last = 0, lift = 0.0;
    for (var i = from; i < to; i++) {
      for (var j = i + 1; j <= to; j++) {
        final chord = xy[j] - xy[i], length = chord.length;
        if (length == 0) continue;
        // Positive is north of the chord.
        final side = chord.x >= 0 ? 1.0 : -1.0;
        var above = 0.0, below = 0.0;
        for (var k = i + 1; k < j; k++) {
          final d = side * (xy[k] - xy[i]).across(chord);
          above = math.max(above, d);
          below = math.min(below, d);
        }
        if (above - below > 14) break;
        if (length > best && above - below <= math.max(3, length * 0.045)) {
          (best, first, last, lift) = (length, i, j, above * side);
        }
      }
    }
    if (best < minM) return;
    final chord = (xy[last] - xy[first]) * (1 / best);
    final up = _Xy(-chord.y, chord.x) * lift;
    out.add((
      length: best,
      base: [flat.back(xy[first] + up), flat.back(xy[last] + up)],
    ));
    search(from, first);
    search(last, to);
  }

  search(0, line.length - 1);
  out.sort((a, b) => b.length.compareTo(a.length));
  return [for (final o in out) o.base];
}

/// "12", "Piste 31 - Panorama" or "4: Panorama", but not "7 Zwerge".
final _numberInName =
    RegExp(r'^(?:(?:Piste|Pista|Slope|Run|Nr\.?|No\.?)\s+(\d+[a-z]?)\b|(\d+[a-z]?)\s*(?:$|[:.–-]))[\s:.–-]*',
        caseSensitive: false);

final _between = RegExp(r'\s*[,;/]\s*');

/// Number and name of a piste as a signpost would show them. Maps often write
/// one into the field of the other.
({String number, String name}) pisteSign(Piste piste) {
  var number = piste.ref?.trim() ?? '', name = piste.name?.trim() ?? '';
  if (number.isNotEmpty && name.startsWith('$number ')) {
    name = name.substring(number.length).trim();
  }
  if (_numberInName.firstMatch(name) case final found?) {
    final inName = found[1] ?? found[2]!;
    if (number.isEmpty || number == inName) {
      number = inName;
      name = name.substring(found.end);
    }
  }
  // Several pistes on one stretch: "12, 11", "Idalpe, 1".
  final numbers = number.split(_between);
  final words = name.split(_between).where((w) => w.isNotEmpty && !numbers.contains(w));
  return (number: numbers.join('/'), name: words.join(' / '));
}

class _Xy {
  const _Xy(this.x, this.y);

  final double x;
  final double y;

  double get length => math.sqrt(x * x + y * y);
  _Xy operator +(_Xy o) => _Xy(x + o.x, y + o.y);
  _Xy operator -(_Xy o) => _Xy(x - o.x, y - o.y);
  _Xy operator *(double f) => _Xy(x * f, y * f);
  double dot(_Xy o) => x * o.x + y * o.y;

  /// How far this leads to the left of [o].
  double across(_Xy o) => (o.x * y - o.y * x) / (o.length == 0 ? 1 : o.length);
}

/// Metres east and north of a place nearby.
class _Flat {
  _Flat(this.origin) : _cos = math.cos(origin.lat * math.pi / 180);

  static const _perDegree = earthRadiusM * math.pi / 180;
  final GeoPoint origin;
  final double _cos;

  _Xy of(GeoPoint p) =>
      _Xy((p.lon - origin.lon) * _cos * _perDegree, (p.lat - origin.lat) * _perDegree);
  GeoPoint back(_Xy p) =>
      GeoPoint(origin.lat + p.y / _perDegree, origin.lon + p.x / _cos / _perDegree);
}
