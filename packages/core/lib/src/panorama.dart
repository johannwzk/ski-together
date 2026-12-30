import 'dart:math' as math;

import 'geo.dart';
import 'ski_map.dart';
import 'spatial.dart';

/// Version of the format of [Panorama.toJson].
const int panoramaFormatVersion = 1;

/// A place on a panorama, measured in widths of the picture: [x] runs from 0 at the left
/// edge to 1 at the right edge, [y] downwards from 0 at the top edge.
class PicturePoint {
  const PicturePoint(this.x, this.y);

  final double x;
  final double y;

  double distanceTo(PicturePoint o) => math.sqrt((x - o.x) * (x - o.x) + (y - o.y) * (y - o.y));

  @override
  bool operator ==(Object other) => other is PicturePoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'PicturePoint(${x.toStringAsFixed(4)}, ${y.toStringAsFixed(4)})';
}

/// Where a place [t] along a lift or piste (0 its first point, 1 its last) is on the picture.
typedef PictureMark = ({double t, PicturePoint at});

/// A lift or piste that was found on the picture.
class PictureLine {
  const PictureLine({required this.id, required this.lengthM, required this.marks});

  /// The id of the [Lift] or [Piste].
  final String id;

  /// How long it was in the map data when it was paired. The map changes: with another
  /// length the marks no longer mean the same places.
  final double lengthM;

  /// At least two, by rising `t`.
  final List<PictureMark> marks;
}

/// Where the resort offers its panorama. The picture belongs to the resort or its painter:
/// the app only ever points to it, and a phone that loads it keeps it to itself.
class PanoramaSource {
  const PanoramaSource({
    required this.file,
    required this.page,
    required this.owner,
    required this.bytes,
    required this.sha256,
    this.pdfPage = 1,
    this.crop = wholePage,
  });

  static const wholePage = [0.0, 0.0, 1.0, 1.0];

  /// The resort's own public address of the PDF.
  final Uri file;

  /// The web page on which the resort offers [file].
  final Uri page;

  /// Whose picture it is, to be named beside it.
  final String owner;
  final int bytes;

  /// Of the file that was paired. Another file may show something else.
  final String sha256;

  /// Counted from 1.
  final int pdfPage;

  /// The panorama's left, top, right and bottom edge as parts of the page's width and
  /// height, when it does not fill the page: many plans are leaflets.
  final List<double> crop;
}

/// What is needed to use a resort's painted panorama as a map: where its lifts and pistes
/// are on the picture. It holds no part of the picture itself.
class Panorama {
  const Panorama({
    required this.id,
    required this.name,
    required this.ratio,
    this.areaIds = const [],
    this.season,
    this.source,
    this.lines = const [],
    this.points = const [],
  });

  final String id;
  final String name;

  /// Height divided by width.
  final double ratio;

  final List<String> areaIds;

  /// Like "2026/27".
  final String? season;
  final PanoramaSource? source;

  final List<PictureLine> lines;

  /// Further known places, such as huts.
  final List<({GeoPoint geo, PicturePoint at})> points;

  Map<String, Object?> toJson() => {
    'v': panoramaFormatVersion,
    'id': id,
    'name': name,
    'ratio': _round(ratio, 1e4),
    if (areaIds.isNotEmpty) 'areas': areaIds,
    'season': ?season,
    if (source case final s?)
      'source': {
        'file': '${s.file}',
        'page': '${s.page}',
        'owner': s.owner,
        'bytes': s.bytes,
        'sha256': s.sha256,
        'pdfPage': s.pdfPage,
        'crop': s.crop,
      },
    'lines': {
      for (final l in lines)
        l.id: [
          l.lengthM.round(),
          for (final m in l.marks) ...[_thousandths(m.t), _units(m.at.x), _units(m.at.y)],
        ],
    },
    if (points.isNotEmpty)
      'points': [
        for (final p in points)
          [_round(p.geo.lat, 1e5), _round(p.geo.lon, 1e5), _units(p.at.x), _units(p.at.y)],
      ],
  };

  /// Throws a [FormatException] for a damaged file or another format version.
  static Panorama fromJson(Map<String, Object?> json) {
    if (json['v'] != panoramaFormatVersion) {
      throw FormatException('Unsupported panorama format: ${json['v']}');
    }
    try {
      return Panorama(
        id: json['id'] as String,
        name: json['name'] as String,
        ratio: (json['ratio'] as num).toDouble(),
        areaIds: (json['areas'] as List? ?? const []).cast<String>(),
        season: json['season'] as String?,
        source: switch (json['source']) {
          final Map<String, Object?> s => PanoramaSource(
            file: Uri.parse(s['file'] as String),
            page: Uri.parse(s['page'] as String),
            owner: s['owner'] as String,
            bytes: s['bytes'] as int,
            sha256: s['sha256'] as String,
            pdfPage: s['pdfPage'] as int,
            crop: [for (final v in s['crop'] as List) (v as num).toDouble()],
          ),
          _ => null,
        },
        lines: [
          for (final MapEntry(:key, :value) in (json['lines'] as Map<String, Object?>).entries)
            _line(key, (value as List).cast<num>()),
        ],
        points: [
          for (final p in (json['points'] as List? ?? const []).cast<List<Object?>>())
            (
              geo: GeoPoint((p[0] as num).toDouble(), (p[1] as num).toDouble()),
              at: PicturePoint((p[2] as num) / 1e4, (p[3] as num) / 1e4),
            ),
        ],
      );
    } on TypeError catch (e) {
      throw FormatException('Damaged panorama: $e');
    }
  }

  static PictureLine _line(String id, List<num> v) {
    if (v.length < 7 || v.length % 3 != 1) throw FormatException('Damaged line $id');
    final marks = [
      for (var i = 1; i < v.length; i += 3)
        (t: v[i] / 1000, at: PicturePoint(v[i + 1] / 1e4, v[i + 2] / 1e4)),
    ];
    for (var i = 0; i + 1 < marks.length; i++) {
      if (marks[i + 1].t <= marks[i].t) throw FormatException('Marks out of order in $id');
    }
    return PictureLine(id: id, lengthM: v[0].toDouble(), marks: marks);
  }
}

double _round(double v, double factor) => (v * factor).round() / factor;
int _thousandths(double v) => (v * 1000).round();
int _units(double v) => (v * 1e4).round();

/// One line of the list of all panoramas: enough to know where there is one.
class PanoramaEntry {
  const PanoramaEntry({
    required this.id,
    required this.name,
    required this.southWest,
    required this.northEast,
  });

  /// Covers everything that is paired on [panorama], as [map] has it.
  factory PanoramaEntry.of(Panorama panorama, SkiMap map) {
    final placed = [
      for (final id in PanoramaPlacer(panorama, map).pairedIds)
        ...?map.liftById[id]?.line ?? map.pisteById[id]?.line,
    ];
    final lats = [for (final p in placed) p.lat], lons = [for (final p in placed) p.lon];
    return PanoramaEntry(
      id: panorama.id,
      name: panorama.name,
      southWest: GeoPoint(lats.reduce(math.min), lons.reduce(math.min)),
      northEast: GeoPoint(lats.reduce(math.max), lons.reduce(math.max)),
    );
  }

  final String id;
  final String name;
  final GeoPoint southWest;
  final GeoPoint northEast;

  GeoPoint get center =>
      GeoPoint((southWest.lat + northEast.lat) / 2, (southWest.lon + northEast.lon) / 2);

  bool contains(GeoPoint p) =>
      p.lat >= southWest.lat &&
      p.lat <= northEast.lat &&
      p.lon >= southWest.lon &&
      p.lon <= northEast.lon;

  double get _size => (northEast.lat - southWest.lat) * (northEast.lon - southWest.lon);
}

/// The one at [at], the smallest where areas overlap.
PanoramaEntry? panoramaAt(Iterable<PanoramaEntry> list, GeoPoint at) {
  PanoramaEntry? best;
  for (final e in list) {
    if (e.contains(at) && (best == null || e._size < best._size)) best = e;
  }
  return best;
}

Map<String, Object?> encodePanoramaList(Iterable<PanoramaEntry> list) => {
  'v': panoramaFormatVersion,
  'maps': [
    for (final e in list)
      {
        'id': e.id,
        'name': e.name,
        'box': [
          for (final v in [e.southWest.lat, e.southWest.lon, e.northEast.lat, e.northEast.lon])
            _round(v, 1e4),
        ],
      },
  ],
};

/// Throws a [FormatException] for a damaged file or another format version.
List<PanoramaEntry> decodePanoramaList(Map<String, Object?> json) {
  if (json['v'] != panoramaFormatVersion) {
    throw FormatException('Unsupported panorama format: ${json['v']}');
  }
  try {
    return [
      for (final e in (json['maps'] as List).cast<Map<String, Object?>>())
        if ((e['box'] as List).cast<num>() case [final s, final w, final n, final east])
          PanoramaEntry(
            id: e['id'] as String,
            name: e['name'] as String,
            southWest: GeoPoint(s.toDouble(), w.toDouble()),
            northEast: GeoPoint(n.toDouble(), east.toDouble()),
          ),
    ];
  } on TypeError catch (e) {
    throw FormatException('Damaged panorama list: $e');
  }
}

/// Where a real place is on the picture.
class PicturePlace {
  const PicturePlace(this.at, {required this.errorWidths, this.on});

  final PicturePoint at;

  /// How far off it may be, in widths of the picture.
  final double errorWidths;

  /// The paired lift or piste it was placed along; null beside the paired ones, where the
  /// place is only guessed from its neighbours.
  final String? on;
}

/// A paired lift or piste near a place on the picture.
class PictureTouch {
  const PictureTouch({
    required this.id,
    required this.distanceWidths,
    required this.fraction,
    required this.geo,
    required this.at,
  });

  /// Of the [Lift] or [Piste].
  final String id;
  final double distanceWidths;

  /// How far along the lift or piste, 0 to 1.
  final double fraction;

  /// That place in the real world.
  final GeoPoint geo;

  /// And on the picture, exactly on the line.
  final PicturePoint at;
}

/// Turns real places into places on a [Panorama] and back.
///
/// A painted panorama has no scale, so nothing is computed from its perspective. A place on
/// a paired lift or piste is put as far along the painted one. Elsewhere it is put where the
/// paired places around it say, as long as they agree with each other.
class PanoramaPlacer {
  PanoramaPlacer(this.panorama, this.map) {
    for (final line in panorama.lines) {
      final lift = map.liftById[line.id], piste = map.pisteById[line.id];
      final geo = lift?.line ?? (piste == null || piste.isArea ? null : piste.line);
      if (geo == null || geo.length < 2) continue;
      final path = _Path(line, geo);
      if ((path.lengthM - line.lengthM).abs() > math.max(15, line.lengthM * 0.03)) continue;
      _paths[line.id] = path;
    }
    _features = [
      for (final l in map.lifts) (id: l.id, line: l.line),
      for (final p in map.pistes)
        if (!p.isArea) (id: p.id, line: p.line),
    ];
    _near = LineGrid([for (final f in _features) f.line]);
    var count = 0;
    var lat = 0.0, lon = 0.0;
    for (final p in _paths.values) {
      for (final m in p.anchors) {
        lat += m.geo.lat;
        lon += m.geo.lon;
        count++;
      }
    }
    for (final p in panorama.points) {
      lat += p.geo.lat;
      lon += p.geo.lon;
      count++;
    }
    if (count == 0) return;
    _lat0 = lat / count;
    _lon0 = lon / count;
    _kmPerLon = 111.195 * math.cos(_lat0 * math.pi / 180);
    for (final p in _paths.values) {
      for (final m in p.anchors) {
        _anchors.add(_Anchor(_east(m.geo), _north(m.geo), m.at, p.id));
      }
    }
    for (final p in panorama.points) {
      _anchors.add(_Anchor(_east(p.geo), _north(p.geo), p.at, null));
    }
  }

  final Panorama panorama;
  final SkiMap map;

  /// This close to a lift or piste, a place counts as on it. GPS among mountains is off by
  /// ten to twenty metres and pistes are mapped as their middle line.
  static const double onLineM = 40;

  /// Places that may be further off than this are not shown.
  static const double maxErrorWidths = 0.03;

  /// How exact places on paired lines are.
  static const double _lineErrorWidths = 0.004;

  final _paths = <String, _Path>{};
  final _anchors = <_Anchor>[];
  late final List<({String id, List<GeoPoint> line})> _features;
  late final LineGrid _near;
  double _lat0 = 0, _lon0 = 0, _kmPerLon = 1;

  double _east(GeoPoint p) => (p.lon - _lon0) * _kmPerLon;
  double _north(GeoPoint p) => (p.lat - _lat0) * 111.195;

  /// The lifts and pistes that are both on the picture and still in the map data.
  Iterable<String> get pairedIds => _paths.keys;

  bool isPaired(String id) => _paths.containsKey(id);

  /// Where [p] is on the picture; null when that is not known well enough. [on] is the lift
  /// or piste the person is known to be on.
  PicturePlace? place(GeoPoint p, {String? on}) {
    final known = on == null ? null : _paths[on];
    if (known != null) {
      final here = projectOnLine(p, known.geo)!;
      if (here.distanceM <= 2 * onLineM && known.shows(here.fraction)) {
        return PicturePlace(known.at(here.fraction), errorWidths: _lineErrorWidths, on: on);
      }
    }
    final best = _nearest(p);
    if (best != null) {
      return PicturePlace(best.path.at(best.t), errorWidths: _lineErrorWidths, on: best.path.id);
    }
    final guess = _guess(_east(p), _north(p));
    return guess == null || guess.errorWidths > maxErrorWidths || !_isInside(guess.at)
        ? null
        : guess;
  }

  bool _isInside(PicturePoint p) => p.x >= 0 && p.x <= 1 && p.y >= 0 && p.y <= panorama.ratio;

  /// The paired line [p] is on. Null when an unpaired one is clearly closer: then the
  /// person is probably there.
  ({_Path path, double t})? _nearest(GeoPoint p) {
    ({_Path path, double t})? best;
    var bestM = onLineM, otherM = double.infinity;
    for (final i in _near.near(p, onLineM)) {
      final f = _features[i];
      final here = projectOnLine(p, f.line);
      if (here == null || here.distanceM > onLineM) continue;
      final path = _paths[f.id];
      if (path == null || !path.shows(here.fraction)) {
        otherM = math.min(otherM, here.distanceM);
      } else if (here.distanceM <= bestM) {
        bestM = here.distanceM;
        best = (path: path, t: here.fraction);
      }
    }
    return otherM + 10 < bestM ? null : best;
  }

  /// Fits the plane around ([e], [n]) to the picture, near anchors counting most, and tells
  /// from their disagreement and distance how wrong it may be.
  PicturePlace? _guess(double e, double n, {String? without}) {
    if (_anchors.length < 4) return null;
    var w = 0.0, we = 0.0, wn = 0.0, wee = 0.0, wnn = 0.0, wen = 0.0;
    var wx = 0.0, wy = 0.0, wex = 0.0, wey = 0.0, wnx = 0.0, wny = 0.0;
    var nearest = double.infinity;
    double weight(double de, double dn) {
      final d2 = de * de + dn * dn + 0.0225;
      return 1 / (d2 * d2);
    }

    for (final a in _anchors) {
      if (without != null && a.id == without) continue;
      final de = a.e - e, dn = a.n - n, k = weight(de, dn);
      nearest = math.min(nearest, de * de + dn * dn);
      w += k;
      we += k * de;
      wn += k * dn;
      wee += k * de * de;
      wnn += k * dn * dn;
      wen += k * de * dn;
      wx += k * a.at.x;
      wy += k * a.at.y;
      wex += k * de * a.at.x;
      wey += k * de * a.at.y;
      wnx += k * dn * a.at.x;
      wny += k * dn * a.at.y;
    }
    if (w == 0) return null;
    final ce = we / w, cn = wn / w, cx = wx / w, cy = wy / w;
    // A little stiffness, so that anchors on one line do not tilt the plane.
    final see = wee / w - ce * ce + 1e-4, snn = wnn / w - cn * cn + 1e-4;
    final sen = wen / w - ce * cn;
    final det = see * snn - sen * sen;
    final sex = wex / w - ce * cx, sey = wey / w - ce * cy;
    final snx = wnx / w - cn * cx, sny = wny / w - cn * cy;
    final xe = (sex * snn - snx * sen) / det, xn = (snx * see - sex * sen) / det;
    final ye = (sey * snn - sny * sen) / det, yn = (sny * see - sey * sen) / det;
    final at = PicturePoint(cx - xe * ce - xn * cn, cy - ye * ce - yn * cn);
    var off = 0.0;
    for (final a in _anchors) {
      if (without != null && a.id == without) continue;
      final de = a.e - e, dn = a.n - n;
      final dx = at.x + xe * de + xn * dn - a.at.x, dy = at.y + ye * de + yn * dn - a.at.y;
      off += weight(de, dn) * (dx * dx + dy * dy);
    }
    final perKm = math.sqrt((xe * xe + xn * xn + ye * ye + yn * yn) / 2);
    return PicturePlace(
      at,
      errorWidths: _lineErrorWidths + 1.5 * math.sqrt(off / w) + 0.4 * perKm * math.sqrt(nearest),
    );
  }

  /// Where [p] would be put if the paired line [id] were not known; for measuring how good
  /// an alignment is.
  PicturePlace? placeWithout(GeoPoint p, String id) => _guess(_east(p), _north(p), without: id);

  /// The painted course of a paired lift or piste between two fractions, in that direction;
  /// null when it is not paired.
  List<PicturePoint>? along(String id, {double from = 0, double to = 1}) =>
      _paths[id]?.between(from, to);

  /// The course of [line] over the picture: along the paired lifts and pistes it follows,
  /// guessed between them, and with a gap where nothing is known or it follows a lift or
  /// piste that is not paired.
  List<List<PicturePoint>> course(List<GeoPoint> line) {
    final samples = _samples(line, 20);
    if (samples.isEmpty) return const [];
    final steps = _follow(samples);
    final parts = <List<PicturePoint>>[];
    List<PicturePoint>? part;
    void add(PicturePoint? p) {
      if (p == null) {
        part = null;
        return;
      }
      if (part == null) parts.add(part = []);
      if (part!.isEmpty || part!.last != p) part!.add(p);
    }

    for (var i = 0; i < samples.length;) {
      final path = steps[i].path;
      if (steps[i] == _Step.unpaired) {
        add(null);
        i++;
        continue;
      }
      if (path == null) {
        final guess = _guess(_east(samples[i]), _north(samples[i]));
        add(guess == null || guess.errorWidths > maxErrorWidths ? null : guess.at);
        i++;
        continue;
      }
      var end = i;
      while (end + 1 < samples.length && steps[end + 1].path == path) {
        end++;
      }
      for (final p in path.between(steps[i].t, steps[end].t)) {
        add(p);
      }
      i = end + 1;
    }
    return [
      for (final p in parts)
        if (p.length > 1) p,
    ];
  }

  /// The paired line each sample is on, preferring to stay on one over hopping between
  /// neighbours: the cheapest sequence of lines (Viterbi).
  List<_Step> _follow(List<GeoPoint> samples) {
    const none = _Step.beside;
    var costs = <_Step, double>{none: 0};
    final before = <Map<_Step, _Step>>[];
    for (final p in samples) {
      final here = <_Step, double>{none: 1.5};
      for (final i in _near.near(p, onLineM)) {
        final f = _features[i];
        final at = projectOnLine(p, f.line);
        if (at == null || at.distanceM > onLineM) continue;
        final path = _paths[f.id];
        if (path == null || !path.shows(at.fraction)) {
          // As in [_nearest]: this one has to be clearly closer.
          final cost = (at.distanceM + 10) / 20;
          here[_Step.unpaired] = math.min(here[_Step.unpaired] ?? cost, cost);
        } else {
          here[_Step(path, at.fraction)] = at.distanceM / 20;
        }
      }
      final next = <_Step, double>{}, from = <_Step, _Step>{};
      for (final MapEntry(key: step, value: cost) in here.entries) {
        var best = double.infinity;
        for (final MapEntry(key: last, value: soFar) in costs.entries) {
          final total = soFar + (last.path == step.path ? 0 : 3);
          if (total < best) {
            best = total;
            from[step] = last;
          }
        }
        next[step] = best + cost;
      }
      before.add(from);
      costs = next;
    }
    var step = costs.entries.reduce((a, b) => b.value < a.value ? b : a).key;
    final steps = List.filled(samples.length, none);
    for (var i = samples.length - 1; i >= 0; i--) {
      steps[i] = step;
      step = before[i][step]!;
    }
    return steps;
  }

  /// The paired lifts and pistes within [withinWidths] of a place on the picture, the
  /// nearest first.
  List<PictureTouch> touch(PicturePoint p, {required double withinWidths}) {
    final found = <PictureTouch>[];
    for (final path in _paths.values) {
      final here = path.nearest(p);
      if (here.distance > withinWidths) continue;
      found.add(
        PictureTouch(
          id: path.id,
          distanceWidths: here.distance,
          fraction: here.t,
          geo: path.geoAt(here.t),
          at: path.at(here.t),
        ),
      );
    }
    return found..sort((a, b) => a.distanceWidths.compareTo(b.distanceWidths));
  }
}

/// [line] with a point at least every [stepM].
List<GeoPoint> _samples(List<GeoPoint> line, double stepM) {
  if (line.length < 2) return line;
  final out = [line.first];
  for (var i = 0; i + 1 < line.length; i++) {
    final a = line[i], b = line[i + 1];
    final n = math.max(1, (distanceM(a, b) / stepM).ceil());
    for (var s = 1; s <= n; s++) {
      out.add(_between(a, b, s / n));
    }
  }
  return out;
}

GeoPoint _between(GeoPoint a, GeoPoint b, double t) {
  final ea = a.ele, eb = b.ele;
  return GeoPoint(
    a.lat + (b.lat - a.lat) * t,
    a.lon + (b.lon - a.lon) * t,
    ea == null || eb == null ? null : ea + (eb - ea) * t,
  );
}

class _Anchor {
  const _Anchor(this.e, this.n, this.at, this.id);

  /// Kilometres east and north of the middle.
  final double e;
  final double n;
  final PicturePoint at;
  final String? id;
}

/// The same path again for the same place on it, whatever its fraction.
class _Step {
  const _Step(this.path, this.t);

  /// Beside all lifts and pistes.
  static const beside = _Step(null, 0);

  /// On one the picture tells nothing about.
  static const unpaired = _Step(null, 1);

  final _Path? path;
  final double t;
}

/// A lift or piste in both worlds.
class _Path {
  _Path(PictureLine line, this.geo) : id = line.id, marks = line.marks {
    var sum = 0.0;
    _alongM.add(0);
    for (var i = 0; i + 1 < geo.length; i++) {
      _alongM.add(sum += distanceM(geo[i], geo[i + 1]));
    }
  }

  final String id;
  final List<GeoPoint> geo;
  final List<PictureMark> marks;
  final _alongM = <double>[];

  double get lengthM => _alongM.last;

  /// Known places about every 150 m, which hold the plane between the lines.
  late final List<({GeoPoint geo, PicturePoint at})> anchors = () {
    final from = marks.first.t, to = marks.last.t;
    final n = math.max(1, (lengthM * (to - from) / 150).ceil());
    return [
      for (var i = 0; i <= n; i++)
        (geo: geoAt(from + (to - from) * i / n), at: at(from + (to - from) * i / n)),
    ];
  }();

  /// Whether the picture shows this part of it.
  bool shows(double t) => (t - marks.first.t) * lengthM > -30 && (t - marks.last.t) * lengthM < 30;

  PicturePoint at(double t) {
    if (t <= marks.first.t) return marks.first.at;
    for (var i = 1; i < marks.length; i++) {
      final a = marks[i - 1], b = marks[i];
      if (t > b.t) continue;
      final s = (t - a.t) / (b.t - a.t);
      return PicturePoint(a.at.x + (b.at.x - a.at.x) * s, a.at.y + (b.at.y - a.at.y) * s);
    }
    return marks.last.at;
  }

  GeoPoint geoAt(double t) {
    final m = t.clamp(0.0, 1.0) * lengthM;
    for (var i = 1; i < geo.length; i++) {
      if (_alongM[i] < m) continue;
      final part = _alongM[i] - _alongM[i - 1];
      return part == 0 ? geo[i] : _between(geo[i - 1], geo[i], (m - _alongM[i - 1]) / part);
    }
    return geo.last;
  }

  List<PicturePoint> between(double from, double to) {
    final low = math.min(from, to), high = math.max(from, to);
    final out = [
      at(low),
      for (final m in marks)
        if (m.t > low && m.t < high) m.at,
      at(high),
    ];
    return from <= to ? out : out.reversed.toList();
  }

  ({double distance, double t}) nearest(PicturePoint p) {
    var best = double.infinity, bestT = 0.0;
    for (var i = 1; i < marks.length; i++) {
      final a = marks[i - 1], b = marks[i];
      final dx = b.at.x - a.at.x, dy = b.at.y - a.at.y, len2 = dx * dx + dy * dy;
      final s = len2 == 0
          ? 0.0
          : (((p.x - a.at.x) * dx + (p.y - a.at.y) * dy) / len2).clamp(0.0, 1.0);
      final d = PicturePoint(a.at.x + dx * s, a.at.y + dy * s).distanceTo(p);
      if (d < best) {
        best = d;
        bestT = a.t + (b.t - a.t) * s;
      }
    }
    return (distance: best, t: bestT);
  }
}
