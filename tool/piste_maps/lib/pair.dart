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

  /// What was found and then left out: another piste has the same line, it is torn
  /// from its neighbour, or it became a point.
  final left = <String, PictureLine>{};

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
  void pairPistes({int rounds = 9}) {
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
      if (round > 1) {
        final claims = _Claims(found, map, _doubt);
        for (final c in candidates) {
          c.claims = claims.at(c.at);
        }
      }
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
    _dropPoints();
    _dropFolded();
    _dropClashes();
    _dropTorn();
  }

  /// Pistes that meet on the mountain meet on the picture. Where two do not, the less certain
  /// one goes.
  void _dropTorn() {
    final joins = [..._joins];
    while (true) {
      var worst = 0.012;
      ({String a, String b, double ta, double tb})? torn;
      for (final j in joins) {
        final a = found[j.a], b = found[j.b];
        if (a == null || b == null) continue;
        final d = _along(a, j.ta).distanceTo(_along(b, j.tb));
        if (d > worst) (worst, torn) = (d, j);
      }
      if (torn == null) return;
      final (id, keeps) = _doubt(torn.a) > _doubt(torn.b) ? (torn.a, torn.b) : (torn.b, torn.a);
      if (recipe.hands.containsKey(id)) {
        notes.add('Paired by hand, but they do not meet: $id and $keeps');
        joins.remove(torn);
        continue;
      }
      notes.add(
        'Piste ${_nameOf(id)} left out: torn from ${_nameOf(keeps)} '
        'by ${(worst * 100).toStringAsFixed(1)} %',
      );
      left[id] = found.remove(id)!;
    }
  }

  /// Where a piste ends at a point of another one: [ta] and [tb] are the parts of their
  /// lengths there.
  late final _joins = [
    for (final p in pistes)
      for (final q in pistes)
        if (p.id != q.id)
          for (final (t, end) in [(0.0, p.line.first), (1.0, p.line.last)])
            if (_shareAt(q.line, end) case final tq?) (a: p.id, b: q.id, ta: t, tb: tq),
  ];

  /// The same for each piste: which part of its own, and the other's.
  late final _joinsOf = () {
    final all = <String, List<({double t, String other, double at})>>{};
    for (final j in _joins) {
      (all[j.a] ??= []).add((t: j.ta, other: j.b, at: j.tb));
      if (j.tb > 0 && j.tb < 1) (all[j.b] ??= []).add((t: j.tb, other: j.a, at: j.ta));
    }
    return all;
  }();

  String _nameOf(String id) => '${map.pisteById[id]!.ref ?? map.pisteById[id]!.name ?? ''} $id';

  /// A piste that became hardly more than a point says nothing about where on it one is.
  void _dropPoints() {
    double widthsPerM(PictureLine l) =>
        PlanLine(0, '', [for (final m in l.marks) m.at]).length / math.max(1, l.lengthM);
    final pairs = [for (final p in pistes) ?found[p.id]];
    if (pairs.isEmpty) return;
    final usual = ([for (final l in pairs) widthsPerM(l)]..sort())[pairs.length ~/ 2];
    for (final l in pairs) {
      if (l.lengthM < 60 || widthsPerM(l) > usual / 4 || recipe.hands.containsKey(l.id)) continue;
      notes.add('Piste ${map.pisteById[l.id]!.ref ?? ''} ${l.id} left out: became a point');
      left[l.id] = found.remove(l.id)!;
    }
  }

  /// A piste that runs back over its own drawn line has two places for the same point of the
  /// picture, often hundreds of metres apart. One that stays where it is for long says little.
  void _dropFolded() {
    for (final p in pistes) {
      final line = found[p.id];
      if (line == null) continue;
      final folded = foldedM(line, p.line);
      if (folded < 20) continue;
      if (recipe.hands.containsKey(p.id)) {
        notes.add('Paired by hand, but folded over $folded m: ${_nameOf(p.id)}');
        continue;
      }
      notes.add('Piste ${_nameOf(p.id)} left out: folded over $folded m');
      left[p.id] = found.remove(p.id)!;
    }
  }

  /// Two pistes that are apart on the mountain cannot be the same line of the picture. Where
  /// the rounds could not settle it, the less certain one goes.
  void _dropClashes() {
    for (final p in [...pistes]..sort((a, b) => _doubt(b.id).compareTo(_doubt(a.id)))) {
      final line = found[p.id];
      if (line == null || recipe.hands.containsKey(p.id)) continue;
      final others = _Claims({...found}..remove(p.id), map, _doubt);
      final own = _course(line, p.line);
      final shared = <String, int>{};
      for (final (at, geo) in own) {
        final ids = {for (final c in others.at(at)) c.id};
        for (final id in ids) {
          if (others.at(at).where((c) => c.id == id).every((c) => _apart(c.geo, geo))) {
            shared[id] = (shared[id] ?? 0) + 1;
          }
        }
      }
      final most = shared.values.fold(0, math.max);
      if (most * _claimStep < math.min(0.008, 0.6 * own.length * _claimStep)) continue;
      final other = shared.entries.firstWhere((e) => e.value == most).key;
      final (id, keeps) = _doubt(p.id) > _doubt(other) ? (p.id, other) : (other, p.id);
      notes.add(
        'Piste ${_nameOf(id)} left out: same line as ${_nameOf(keeps)} '
        '(${_doubt(id).toStringAsFixed(2)}, ${_doubt(keeps).toStringAsFixed(2)})',
      );
      left[id] = found.remove(id)!;
    }
  }

  /// The higher, the sooner a piste gives way to another one. A short one has little that tells
  /// where it belongs.
  double _doubt(String id) => recipe.hands.containsKey(id)
      ? 0
      : (scores[id] ?? 9) + 150 / math.max(1, lineLengthM(map.pisteById[id]!.line));

  (PictureLine, double)? _fitPiste(
    Piste piste,
    PanoramaPlacer placer,
    List<_Candidate> candidates,
    Map<int, Set<String>> marked,
    bool named,
  ) {
    final lengthM = lineLengthM(piste.line);
    final steps = (lengthM / 60).ceil().clamp(3, 60);
    final before = _doubt(piste.id);
    final ground = [for (var i = 0; i <= steps; i++) _at(piste.line, i / steps)];
    final expected = <PicturePlace>[];
    for (final g in ground) {
      final p = placer.placeWithout(g, piste.id);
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
    // Where the pistes that meet this one are, and how much that counts.
    final meet = <int, List<(PicturePoint, double)>>{};
    for (final j in _joinsOf[piste.id] ?? const <({double t, String other, double at})>[]) {
      final other = found[j.other];
      if (other == null) continue;
      (meet[(j.t * steps).round()] ??= []).add((_along(other, j.at), 1 / (0.3 + _doubt(j.other))));
    }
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
        final geo = ground[i];
        final taken = c.claims.any(
          (o) =>
              o.id != piste.id &&
              o.score < before &&
              _apart(o.geo, geo) &&
              !c.claims.any((q) => q.id == o.id && !_apart(q.geo, geo)),
        );
        var apart = 0.0, weights = 0.5;
        for (final (at, weight) in meet[i] ?? const <(PicturePoint, double)>[]) {
          apart += weight * math.min(3, math.pow(c.at.distanceTo(at) / 0.006, 2));
          weights += weight;
        }
        layer.add(c);
        own.add(
          apart / weights +
              0.5 * math.pow(off / reach, 2) +
              (taken ? 1.5 : 0) +
              (difficulties.contains(piste.difficulty) ? 0 : 0.8) +
              (!named || names.isEmpty
                  ? 0.3
                  : names.contains(piste.id)
                  ? 0
                  : 1.0),
        );
      }
      if (layer.isEmpty) return null;
      // Each place twice, once for each way along its line: nobody turns round on a piste.
      final cost = List.filled(2 * layer.length, none), back = List.filled(2 * layer.length, 0);
      if (i == 0) {
        for (var k = 0; k < cost.length; k++) {
          cost[k] = own[k >> 1];
        }
      } else {
        final last = layers.last, lastCost = costs.last;
        final wx = want.at.x - expected[i - 1].at.x, wy = want.at.y - expected[i - 1].at.y;
        final step = math.sqrt(wx * wx + wy * wy) + 0.002;
        for (var k = 0; k < cost.length; k++) {
          final c = layer[k >> 1];
          for (var j = 0; j < lastCost.length; j++) {
            if (lastCost[j] >= cost[k]) continue;
            final b = last[j >> 1];
            final dx = c.at.x - b.at.x - wx, dy = c.at.y - b.at.y - wy;
            var total = lastCost[j] + 0.8 * math.sqrt(dx * dx + dy * dy) / step;
            if (c.line != b.line) {
              total += 1 + c.at.distanceTo(b.at) / 0.004;
            } else {
              if (k.isOdd ? c.along > b.along : c.along < b.along) continue;
              if (k.isOdd != j.isOdd) total += 4;
            }
            if (total < cost[k]) {
              cost[k] = total;
              back[k] = j;
            }
          }
          cost[k] += own[k >> 1];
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
      path.add((t: i / steps, at: layers[i][k >> 1].at));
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

  /// Which pistes are there already.
  List<_Claim> claims = const [];
}

typedef _Claim = ({String id, GeoPoint geo, double score});

const _claimStep = 0.002;

/// Further than a wide piste and what the marks leave out.
bool _apart(GeoPoint a, GeoPoint b) => distanceM(a, b) > 100;

/// A piste's course on the picture in small steps, and where that is on the mountain.
List<(PicturePoint, GeoPoint)> _course(PictureLine line, List<GeoPoint> geo) {
  final out = <(PicturePoint, GeoPoint)>[];
  for (var i = 0; i + 1 < line.marks.length; i++) {
    final a = line.marks[i], b = line.marks[i + 1];
    final n = (a.at.distanceTo(b.at) / _claimStep).ceil();
    for (var k = 0; k < n; k++) {
      final s = k / n;
      out.add((
        PicturePoint(a.at.x + (b.at.x - a.at.x) * s, a.at.y + (b.at.y - a.at.y) * s),
        _at(geo, a.t + (b.t - a.t) * s),
      ));
    }
  }
  return out..add((line.marks.last.at, geo.last));
}

/// Which pistes have which part of the picture.
class _Claims {
  _Claims(Map<String, PictureLine> found, SkiMap map, double Function(String id) doubt) {
    for (final line in found.values) {
      final geo = map.pisteById[line.id]?.line;
      if (geo == null) continue;
      for (final (at, g) in _course(line, geo)) {
        (_cells[_cell(at.x, at.y)] ??= []).add((
          at: at,
          claim: (id: line.id, geo: g, score: doubt(line.id)),
        ));
      }
    }
  }

  static const _reach = 0.003;
  final _cells = <(int, int), List<({PicturePoint at, _Claim claim})>>{};

  static (int, int) _cell(double x, double y) => ((x / _reach).floor(), (y / _reach).floor());

  List<_Claim> at(PicturePoint p) {
    final (cx, cy) = _cell(p.x, p.y);
    return [
      for (var x = cx - 1; x <= cx + 1; x++)
        for (var y = cy - 1; y <= cy + 1; y++)
          for (final c in _cells[(x, y)] ?? const <({PicturePoint at, _Claim claim})>[])
            if (c.at.distanceTo(p) < _reach) c.claim,
    ];
  }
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

/// Which part of [line] lies before [p], if one of its points is there.
double? _shareAt(List<GeoPoint> line, GeoPoint p) {
  var length = 0.0;
  double? at;
  for (var i = 0; i < line.length; i++) {
    if (i > 0) length += distanceM(line[i - 1], line[i]);
    if (at == null && distanceM(line[i], p) < 5) at = length;
  }
  return at == null || length == 0 ? null : at / length;
}

PicturePoint _along(PictureLine line, double t) {
  for (var i = 0; i + 1 < line.marks.length; i++) {
    final a = line.marks[i], b = line.marks[i + 1];
    if (t > b.t && i + 2 < line.marks.length) continue;
    final s = b.t == a.t ? 0.0 : (t - a.t) / (b.t - a.t);
    return PicturePoint(a.at.x + (b.at.x - a.at.x) * s, a.at.y + (b.at.y - a.at.y) * s);
  }
  return line.marks.first.at;
}

/// How many metres of a piste lie on the picture where another part of it lies that is far away:
/// it comes back to the same place, or it does not move on for more than 150 m.
int foldedM(PictureLine line, List<GeoPoint> geo) {
  final steps = math.max(2, line.lengthM ~/ 10);
  final all = [
    for (var i = 0; i <= steps; i++) (at: _along(line, i / steps), geo: _at(geo, i / steps)),
  ];
  var folded = 0;
  for (var i = 0; i < all.length; i++) {
    var away = 0.0;
    for (var j = i + 1; j < all.length; j++) {
      final d = all[i].at.distanceTo(all[j].at);
      away = math.max(away, d);
      if (d > 0.0015) continue;
      if (distanceM(all[i].geo, all[j].geo) < (away > 0.004 ? 60 : 150)) continue;
      folded += 10;
      break;
    }
  }
  return folded;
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
