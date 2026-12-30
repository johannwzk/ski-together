import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';

import 'drawing.dart';

/// What a person has to say about one panorama, see README.md.
class Recipe {
  Recipe({
    required this.id,
    required this.name,
    required this.areaIds,
    this.season,
    this.source,
    this.liftStyles = const [],
    this.minLiftLength = 0.012,
    this.maxLiftScore = 0.06,
    this.pisteStyles = const {},
    this.labels = const {},
    this.crop = const [0, 0, 1, 1],
    this.without = const [],
    this.seeds = const {},
    this.hands = const {},
    this.skip = const {},
  });

  factory Recipe.fromJson(Map<String, Object?> j) {
    Map<String, Object?> map(String key) => (j[key] as Map<String, Object?>?) ?? const {};
    return Recipe(
      id: j['id'] as String,
      name: j['name'] as String,
      areaIds: (j['areas'] as List).cast<String>(),
      season: j['season'] as String?,
      source: switch (j['source']) {
        final Map<String, Object?> s => PanoramaSource(
          file: Uri.parse(s['file'] as String),
          page: Uri.parse(s['page'] as String),
          owner: s['owner'] as String,
          bytes: s['bytes'] as int,
          sha256: s['sha256'] as String,
          pdfPage: s['pdfPage'] as int? ?? 1,
          crop: _box(j['crop']) ?? PanoramaSource.wholePage,
        ),
        _ => null,
      },
      liftStyles: (j['liftStyles'] as List? ?? const []).cast<String>(),
      minLiftLength: (j['minLiftLength'] as num?)?.toDouble() ?? 0.012,
      maxLiftScore: (j['maxLiftScore'] as num?)?.toDouble() ?? 0.06,
      pisteStyles: {
        for (final MapEntry(:key, :value) in map('pisteStyles').entries)
          key: {for (final d in (value as List).cast<String>()) Difficulty.parse(d)},
      },
      labels: map('labels').cast<String, String>(),
      crop: _box(j['crop']) ?? const [0, 0, 1, 1],
      without: [for (final b in j['without'] as List? ?? const []) _box(b)!],
      seeds: {for (final MapEntry(:key, :value) in map('seeds').entries) key: _box(value)!},
      hands: {
        for (final MapEntry(:key, :value) in map('hands').entries)
          key: [for (final v in value as List) (v as num).toDouble()],
      },
      skip: {...(j['skip'] as List? ?? const []).cast<String>()},
    );
  }

  static List<double>? _box(Object? v) =>
      v == null ? null : [for (final n in v as List) (n as num).toDouble()];

  final String id;
  final String name;
  final List<String> areaIds;
  final String? season;
  final PanoramaSource? source;

  /// Styles of [PlanLine] that are lifts.
  final List<String> liftStyles;

  /// Shorter lines in such a style are something else.
  final double minLiftLength;

  /// How far, in widths and for both ends together, a lift's line may be from where the
  /// others say it should be.
  final double maxLiftScore;

  /// Which difficulties a style stands for.
  final Map<String, Set<Difficulty>> pisteStyles;

  /// Feature id to its text on the picture, where that is neither its number nor its name;
  /// empty: nothing there.
  final Map<String, String> labels;

  /// The panorama's left, top, right and bottom edge on the page, as parts of its width and
  /// height.
  final List<double> crop;

  /// See [PictureFrame.without].
  final List<List<double>> without;

  /// Lift id to roughly where its bottom and top are, `x, y, x, y` in widths, for plans
  /// without lift numbers. Four to six well spread ones are enough to find the others.
  final Map<String, List<double>> seeds;

  /// Pairs made by eye: feature id to `t, x, y, t, x, y, …`, x and y in widths.
  final Map<String, List<double>> hands;

  /// Features that must not be paired.
  final Set<String> skip;
}

class Pairing {
  Pairing(this.recipe, this.map, this.lines, this.labels, this.ratio, {this.blind = false}) {
    lifts = [
      for (final l in map.lifts)
        if (_inAreas(l.areaIds) && !recipe.skip.contains(l.id)) l,
    ];
    pistes = [
      for (final p in map.pistes)
        if (_inAreas(p.areaIds) && !p.isArea && !recipe.skip.contains(p.id)) p,
    ];
    for (final MapEntry(key: id, value: v) in recipe.hands.entries) {
      final geo = map.liftById[id]?.line ?? map.pisteById[id]?.line;
      if (geo == null) {
        notes.add('$id was paired by hand but is not in the map data');
        continue;
      }
      found[id] = PictureLine(
        id: id,
        lengthM: lineLengthM(geo),
        marks: [
          for (var i = 0; i < v.length; i += 3) (t: v[i], at: PicturePoint(v[i + 1], v[i + 2])),
        ],
      );
    }
  }

  final Recipe recipe;
  final SkiMap map;
  final List<PlanLine> lines;
  final List<Label> labels;
  final double ratio;

  /// Leaves the names and numbers of the pistes unused, so that they can be the test.
  final bool blind;
  late final List<Lift> lifts;
  late final List<Piste> pistes;

  final found = <String, PictureLine>{};

  /// How doubtful a pair is; what is good depends on the kind.
  final scores = <String, double>{};
  final notes = <String>[];

  /// Lifts whose name was found on the picture.
  var named = 0;

  bool _inAreas(List<String> ids) => ids.any(recipe.areaIds.contains);

  Panorama get panorama => Panorama(
    id: recipe.id,
    name: recipe.name,
    areaIds: recipe.areaIds,
    season: recipe.season,
    source: recipe.source,
    ratio: ratio,
    lines: found.values.toList(),
  );

  late final _wordsAt = () {
    final all = <String, List<PicturePoint>>{};
    for (final l in labels) {
      if (l.at.x < 0 || l.at.x > 1 || l.at.y < 0 || l.at.y > ratio) continue;
      (all[_plain(l.text)] ??= []).add(l.at);
    }
    return all;
  }();

  /// Where a lift's or piste's name stands: its number or, without one on the picture, the
  /// rarest word of its name.
  List<PicturePoint> labelsOf(String id, List<String> numbers, String? name) {
    final own = recipe.labels[id];
    if (own == '') return const [];
    for (final ref in own == null ? numbers : [own]) {
      final exact = _wordsAt[_plain(ref)];
      if (exact != null) return exact;
    }
    List<PicturePoint>? best;
    for (final word in (own ?? name ?? '').split(RegExp(r"[\s\-/,().–']+"))) {
      final plain = _plain(word);
      if (plain.length < 4 || _common.contains(plain)) continue;
      final at = _wordsAt[plain];
      if (at != null && at.length <= 4 && (best == null || at.length < best.length)) best = at;
    }
    return best ?? const [];
  }

  /// How many of the paired pistes that have a name or number on the picture lie at it.
  (int, int) get atTheirNames {
    var right = 0, all = 0;
    for (final p in pistes) {
      final line = found[p.id];
      final at = labelsOf(p.id, p.refs, p.name);
      if (line == null || at.isEmpty) continue;
      all++;
      final drawn = PlanLine(0, '', [for (final m in line.marks) m.at]);
      if (at.any((l) => drawn.distanceTo(l) < 0.008)) right++;
    }
    return (right, all);
  }

  /// What a person sees who taps on the printed piste numbers: how many name the right
  /// piste, how many another one, how many none, and what went wrong.
  ({int right, int none, List<String> wrong}) get tapsOnNumbers {
    final byRef = <String, Set<String>>{};
    for (final p in pistes) {
      for (final ref in p.refs) {
        (byRef[_plain(ref)] ??= {}).add(p.id);
        // Maps often print 14 where OpenStreetMap tells 14a from 14b.
        final number = RegExp(r'^\d+').stringMatch(_plain(ref));
        if (number != null) (byRef[number] ??= {}).add(p.id);
      }
    }
    final placer = PanoramaPlacer(panorama, map);
    var right = 0, none = 0;
    final wrong = <String>[];
    for (final MapEntry(key: text, value: places) in _wordsAt.entries) {
      final meant = byRef[text];
      if (meant == null) continue;
      for (final at in places) {
        final near = [
          for (final t in placer.touch(at, withinWidths: 0.012))
            if (map.pisteById.containsKey(t.id)) t,
        ];
        if (near.isEmpty) {
          none++;
          wrong.add('$text: nothing at $at');
        } else if (near.any(
          (t) => t.distanceWidths < near.first.distanceWidths + 0.002 && meant.contains(t.id),
        )) {
          right++;
        } else {
          final is_ = map.pisteById[near.first.id]!;
          final other = near.where((t) => meant.contains(t.id)).firstOrNull;
          wrong.add(
            '$text: ${is_.refs.join('/')} ${is_.id} at $at ${near.first.distanceWidths.toStringAsFixed(4)}'
            '${other == null ? '' : ', right one ${other.distanceWidths.toStringAsFixed(4)}'}',
          );
        }
      }
    }
    return (right: right, none: none, wrong: wrong);
  }

  /// Finds the line of every lift: first a rough model from where the lifts' names stand,
  /// then again and again a better one from the lines that fit.
  void pairLifts() {
    final drawn = _joined([
      for (final l in lines)
        if (recipe.liftStyles.contains(l.style)) l,
    ]).where((l) => l.$1.length >= recipe.minLiftLength).toList();
    final open = [
      for (final l in lifts)
        if (!found.containsKey(l.id)) l,
    ];
    final textAt = {
      for (final l in open) l.id: labelsOf(l.id, [?l.ref], l.name),
    };
    named = textAt.values.where((t) => t.isNotEmpty).length;
    final model = _RoughModel([for (final l in lifts) l.bottom]);
    void addKnown(double seedWeight) {
      for (final h in found.values) {
        final geo = map.liftById[h.id]?.line;
        if (geo == null) continue;
        model.add(geo.first, h.marks.first.at);
        model.add(geo.last, h.marks.last.at);
      }
      for (final MapEntry(key: id, value: v) in recipe.seeds.entries) {
        final geo = map.liftById[id]?.line;
        if (geo == null) {
          notes.add('Seed $id is not in the map data');
          continue;
        }
        model.add(geo.first, PicturePoint(v[0], v[1]), seedWeight);
        model.add(geo.last, PicturePoint(v[2], v[3]), seedWeight);
      }
    }

    for (final l in open) {
      for (final at in textAt[l.id]!) {
        model.add(_middle(l.line), at, 1 / textAt[l.id]!.length);
      }
    }
    addKnown(5);
    if (model.count < 4) {
      notes.add('Too few lift names on the picture: pair at least four lifts by hand');
      return;
    }
    model.fit(robust: 0.03);
    final partsOf = {for (final (line, parts) in drawn) line: parts};
    var chosen = <String, (PlanLine, bool, double)>{};
    for (var round = 0; round < 8; round++) {
      final options = <(double, Lift, PlanLine, bool)>[];
      for (final lift in open) {
        final seed = recipe.seeds[lift.id];
        final a = seed == null ? model.at(lift.bottom) : PicturePoint(seed[0], seed[1]);
        final b = seed == null ? model.at(lift.top) : PicturePoint(seed[2], seed[3]);
        final texts = textAt[lift.id]!;
        for (final (line, _) in drawn) {
          var text = texts.isEmpty ? 0.005 : 0.02;
          for (final at in texts) {
            text = math.min(text, line.distanceTo(at));
          }
          for (final back in [false, true]) {
            final from = back ? line.points.last : line.points.first;
            final to = back ? line.points.first : line.points.last;
            final score = a.distanceTo(from) + b.distanceTo(to) + 2 * text;
            if (score < 0.4) options.add((score, lift, line, back));
          }
        }
      }
      options.sort((a, b) => a.$1.compareTo(b.$1));
      final taken = <int>{};
      chosen = {};
      for (final (score, lift, line, back) in options) {
        final parts = partsOf[line]!;
        if (chosen.containsKey(lift.id) || parts.any(taken.contains)) continue;
        chosen[lift.id] = (line, back, score);
        taken.addAll(parts);
      }
      model.clear();
      addKnown(0.2);
      for (final MapEntry(key: id, value: (line, back, score)) in chosen.entries) {
        final geo = map.liftById[id]!.line, weight = 1 / (1 + math.pow(score / 0.04, 2));
        for (final t in [0.0, 0.5, 1.0]) {
          model.add(_at(geo, t), line.at(line.length * (back ? 1 - t : t)), weight);
        }
      }
      model.fit(curved: true);
    }
    for (final MapEntry(key: id, value: (line, back, score)) in chosen.entries) {
      final lift = map.liftById[id]!;
      scores[id] = score;
      if (score > recipe.maxLiftScore) {
        notes.add('Lift ${lift.ref} ${lift.name}: no line fits (${score.toStringAsFixed(3)})');
        continue;
      }
      found[id] = PictureLine(
        id: id,
        lengthM: lineLengthM(lift.line),
        marks: _marks([
          for (var i = 0; i < line.points.length; i++)
            (t: line.along[i] / line.length, at: line.points[i]),
        ], back),
      );
    }
    for (final l in open) {
      if (!chosen.containsKey(l.id)) notes.add('Lift ${l.ref} ${l.name}: no line left');
    }
  }

  /// Finds the course of every piste: as a sequence of places on drawn lines of its colour
  /// that moves the way the neighbourhood says it should. Well-founded ones are kept and
  /// help to place the others in the next round.
  void pairPistes({int rounds = 5}) {
    final drawn = [
      for (final l in lines)
        if (recipe.pisteStyles.containsKey(l.style)) l,
    ];
    // Which pistes' numbers or names stand at which line.
    final marked = <int, Set<String>>{for (final line in drawn) line.index: {}};
    final named = <String>{};
    if (!blind) {
      for (final p in pistes) {
        final at = labelsOf(p.id, p.refs, p.name);
        if (at.isEmpty) continue;
        named.add(p.id);
        for (final line in drawn) {
          if (at.any((l) => line.distanceTo(l) < 0.005)) marked[line.index]!.add(p.id);
        }
      }
    }
    final candidates = <_Candidate>[
      for (final line in drawn)
        for (var i = 0; i <= (line.length / 0.002).ceil(); i++)
          _Candidate(
            line,
            line.length * i / (line.length / 0.002).ceil(),
            line.at(line.length * i / (line.length / 0.002).ceil()),
          ),
    ];
    for (var round = 0; round < rounds; round++) {
      final placer = PanoramaPlacer(panorama, map);
      final next = <String, (PictureLine, double)>{};
      for (final p in pistes) {
        if (recipe.hands.containsKey(p.id)) continue;
        final fit = _fitPiste(p, placer, candidates, marked, named.contains(p.id));
        if (fit != null) next[p.id] = fit;
      }
      final limit = round < 2 ? 1.0 : 1.4;
      for (final p in pistes) {
        if (recipe.hands.containsKey(p.id)) continue;
        final fit = next[p.id];
        if (fit != null) scores[p.id] = fit.$2;
        if (fit != null && fit.$2 < limit) {
          found[p.id] = fit.$1;
        } else {
          found.remove(p.id);
        }
      }
    }
  }

  (PictureLine, double)? _fitPiste(
    Piste piste,
    PanoramaPlacer placer,
    List<_Candidate> candidates,
    Map<int, Set<String>> marked,
    bool named,
  ) {
    final lengthM = lineLengthM(piste.line);
    final steps = (lengthM / 60).ceil().clamp(3, 60);
    final expected = <PicturePlace>[];
    for (var i = 0; i <= steps; i++) {
      final p = placer.placeWithout(_at(piste.line, i / steps), piste.id);
      if (p == null) return null;
      expected.add(p);
    }
    final xs = [for (final p in expected) p.at.x]..sort(),
        ys = [for (final p in expected) p.at.y]..sort();
    final nearby = [
      for (final c in candidates)
        if (c.at.x > xs.first - 0.04 &&
            c.at.x < xs.last + 0.04 &&
            c.at.y > ys.first - 0.04 &&
            c.at.y < ys.last + 0.04)
          c,
    ];
    const none = 1e9;
    final layers = <List<_Candidate>>[], costs = <List<double>>[], from = <List<int>>[];
    for (var i = 0; i <= steps; i++) {
      final want = expected[i];
      final reach = (want.errorWidths * 1.5).clamp(0.012, 0.04);
      final layer = <_Candidate>[], own = <double>[];
      for (final c in nearby) {
        final off = c.at.distanceTo(want.at);
        if (off > reach) continue;
        final difficulties = recipe.pisteStyles[c.line.style]!;
        final names = marked[c.line.index]!;
        layer.add(c);
        own.add(
          0.5 * math.pow(off / reach, 2) +
              (difficulties.contains(piste.difficulty) ? 0 : 0.8) +
              (!named || names.isEmpty
                  ? 0.3
                  : names.contains(piste.id)
                  ? 0
                  : 1.0),
        );
      }
      if (layer.isEmpty) return null;
      final cost = List.filled(layer.length, none), back = List.filled(layer.length, 0);
      if (i == 0) {
        cost.setAll(0, own);
      } else {
        final last = layers.last, lastCost = costs.last;
        final wx = want.at.x - expected[i - 1].at.x, wy = want.at.y - expected[i - 1].at.y;
        final step = math.sqrt(wx * wx + wy * wy) + 0.002;
        for (var k = 0; k < layer.length; k++) {
          final c = layer[k];
          for (var j = 0; j < last.length; j++) {
            if (lastCost[j] >= cost[k]) continue;
            final b = last[j];
            final dx = c.at.x - b.at.x - wx, dy = c.at.y - b.at.y - wy;
            var total = lastCost[j] + 0.8 * math.sqrt(dx * dx + dy * dy) / step;
            if (c.line != b.line) total += 1 + c.at.distanceTo(b.at) / 0.004;
            if (total < cost[k]) {
              cost[k] = total;
              back[k] = j;
            }
          }
          cost[k] += own[k];
        }
      }
      layers.add(layer);
      costs.add(cost);
      from.add(back);
    }
    var k = 0;
    for (var j = 1; j < costs.last.length; j++) {
      if (costs.last[j] < costs.last[k]) k = j;
    }
    final total = costs.last[k];
    final path = <PictureMark>[];
    for (var i = steps; i >= 0; i--) {
      path.add((t: i / steps, at: layers[i][k].at));
      k = from[i][k];
    }
    return (
      PictureLine(id: piste.id, lengthM: lengthM, marks: _marks(path.reversed.toList(), false)),
      total / (steps + 1),
    );
  }
}

/// The lines and what two or three of them make together: a lift is often drawn in pieces.
List<(PlanLine, Set<int>)> _joined(List<PlanLine> lines) {
  final all = <(PlanLine, Set<int>)>[
    for (final l in lines) (l, {l.index}),
  ];
  (double, double) course(PicturePoint a, PicturePoint b) {
    final d = a.distanceTo(b);
    return d == 0 ? (0, 0) : ((b.x - a.x) / d, (b.y - a.y) / d);
  }

  // Dashes and letters in the same colour are not lifts.
  final pieces = [
    for (final l in lines)
      if (l.length > 0.004) l,
  ];
  final seen = <String>{};
  var last = [
    for (final l in pieces) (l, {l.index}),
  ];
  for (var round = 0; round < 2; round++) {
    final next = <(PlanLine, Set<int>)>[];
    for (final (a, parts) in last) {
      for (final b in pieces) {
        if (parts.contains(b.index)) continue;
        final ends = [a.points.first, a.points.last];
        if (ends.every(
          (e) => e.distanceTo(b.points.first) > 0.012 && e.distanceTo(b.points.last) > 0.012,
        )) {
          continue;
        }
        for (final (p, q) in [
          (a.points, b.points),
          (a.points, b.points.reversed.toList()),
          (a.points.reversed.toList(), b.points),
          (a.points.reversed.toList(), b.points.reversed.toList()),
        ]) {
          if (p.last.distanceTo(q.first) > 0.012) continue;
          final (ax, ay) = course(p.first, p.last);
          final (bx, by) = course(q.first, q.last);
          if (ax * bx + ay * by < 0.9) continue;
          final together = {...parts, b.index};
          if (!seen.add((together.toList()..sort()).join(' '))) continue;
          next.add((PlanLine(a.index, a.style, [...p, ...q]), together));
        }
      }
    }
    all.addAll(next);
    last = next;
  }
  return all;
}

class _Candidate {
  _Candidate(this.line, this.along, this.at);

  final PlanLine line;
  final double along;
  final PicturePoint at;
}

const _common = {
  ...{'express', 'press', 'lift', 'bahn', 'tapis', 'telesiege', 'telecabine', 'teleski', 'stade'},
  ...{'super', 'grand', 'grande', 'petit', 'petite', 'pointe', 'skilift', 'sektion', 'blanc'},
};

/// Lower case and without accents: plans and map data differ in those.
String _plain(String text) => text.toLowerCase().replaceAllMapped(
  RegExp('[àâäáéèêëíîïóôöòúûüùç]'),
  (m) => 'aaaaeeeeiiioooouuuuc'['àâäáéèêëíîïóôöòúûüùç'.indexOf(m[0]!)],
);

GeoPoint _middle(List<GeoPoint> line) => _at(line, 0.5);

GeoPoint _at(List<GeoPoint> line, double t) {
  var rest = lineLengthM(line) * t;
  for (var i = 0; i + 1 < line.length; i++) {
    final a = line[i], b = line[i + 1], d = distanceM(a, b);
    if (rest <= d && d > 0) {
      final s = rest / d, ea = a.ele, eb = b.ele;
      return GeoPoint(
        a.lat + (b.lat - a.lat) * s,
        a.lon + (b.lon - a.lon) * s,
        ea == null || eb == null ? null : ea + (eb - ea) * s,
      );
    }
    rest -= d;
  }
  return line.last;
}

/// As few marks as describe the course within a few thousandths of the width: the
/// alignment holds measured places and not a copy of the drawing.
List<PictureMark> _marks(List<PictureMark> all, bool back) {
  final path = [for (final m in back ? all.reversed : all) (t: back ? 1 - m.t : m.t, at: m.at)];
  final keep = <int>{0, path.length - 1};
  void split(int a, int b) {
    var worst = 0.0025, at = -1;
    for (var i = a + 1; i < b; i++) {
      final s = (path[i].t - path[a].t) / (path[b].t - path[a].t);
      final p = path[a].at, q = path[b].at;
      final d = PicturePoint(p.x + (q.x - p.x) * s, p.y + (q.y - p.y) * s).distanceTo(path[i].at);
      if (d > worst) {
        worst = d;
        at = i;
      }
    }
    if (at < 0) return;
    keep.add(at);
    split(a, at);
    split(at, b);
  }

  split(0, path.length - 1);
  final marks = <PictureMark>[];
  for (final i in keep.toList()..sort()) {
    if (marks.isEmpty || path[i].t - marks.last.t > 0.0015) marks.add(path[i]);
  }
  return marks;
}

/// One curved plane for the whole area, good enough to tell which line is meant.
class _RoughModel {
  _RoughModel(List<GeoPoint> middleOf)
    : _lat = middleOf.map((p) => p.lat).reduce((a, b) => a + b) / middleOf.length,
      _lon = middleOf.map((p) => p.lon).reduce((a, b) => a + b) / middleOf.length;

  final double _lat;
  final double _lon;
  final _x = <GeoPoint>[];
  final _y = <PicturePoint>[];
  final _w = <double>[];
  var _curved = false;
  List<List<double>> _c = const [];

  int get count => _x.length;

  void add(GeoPoint geo, PicturePoint at, [double weight = 1]) {
    _x.add(geo);
    _y.add(at);
    _w.add(weight);
  }

  void clear() {
    _x.clear();
    _y.clear();
    _w.clear();
  }

  List<double> _terms(GeoPoint p) {
    final e = (p.lon - _lon) * 111.195 * math.cos(_lat * math.pi / 180);
    final n = (p.lat - _lat) * 111.195, h = (p.ele ?? 1500) / 1000;
    return [
      1,
      e,
      n,
      h,
      if (_curved) ...[e * e / 5, n * n / 5, e * n / 5, h * e / 2, h * n / 2],
    ];
  }

  void fit({bool curved = false, double? robust}) {
    _curved = curved;
    final x = [for (final p in _x) _terms(p)];
    var w = [..._w];
    for (var round = 0; round < (robust == null ? 1 : 30); round++) {
      _solve(x, w);
      if (robust == null) return;
      w = [
        for (var i = 0; i < _x.length; i++)
          _w[i] / (1 + math.pow(at(_x[i]).distanceTo(_y[i]) / robust, 2)),
      ];
    }
  }

  void _solve(List<List<double>> x, List<double> w) {
    final n = x.first.length;
    final total = w.fold(0.0, (a, b) => a + b);
    final m = [for (var i = 0; i < n; i++) List.filled(n + 2, 0.0)];
    for (var k = 0; k < x.length; k++) {
      for (var i = 0; i < n; i++) {
        for (var j = 0; j < n; j++) {
          m[i][j] += w[k] * x[k][i] * x[k][j];
        }
        m[i][n] += w[k] * x[k][i] * _y[k].x;
        m[i][n + 1] += w[k] * x[k][i] * _y[k].y;
      }
    }
    for (var i = 1; i < n; i++) {
      m[i][i] += total * (i < 4 ? 5e-5 : 1e-3);
    }
    for (var i = 0; i < n; i++) {
      var p = i;
      for (var r = i + 1; r < n; r++) {
        if (m[r][i].abs() > m[p][i].abs()) p = r;
      }
      final row = m[p];
      m[p] = m[i];
      m[i] = [for (final v in row) v / (row[i] == 0 ? 1e-12 : row[i])];
      for (var r = 0; r < n; r++) {
        if (r == i) continue;
        final f = m[r][i];
        for (var j = i; j < n + 2; j++) {
          m[r][j] -= f * m[i][j];
        }
      }
    }
    _c = [for (final row in m) row.sublist(n)];
  }

  PicturePoint at(GeoPoint p) {
    final t = _terms(p);
    var x = 0.0, y = 0.0;
    for (var i = 0; i < t.length; i++) {
      x += t[i] * _c[i][0];
      y += t[i] * _c[i][1];
    }
    return PicturePoint(x, y);
  }
}
