import 'dart:math' as math;

import 'geo.dart';
import 'own_place.dart';
import 'ski_map.dart';

/// What one can look for on the map.
enum FindKind { hut, toilets, lift, piste, own }

/// Something the search found: a lift, a piste or a place.
class Find {
  Find._(this.kind, {this.name, this.ref, this.lift, this.sections = const [], this.place, this.own});

  final FindKind kind;
  final String? name;

  /// Number of a piste or lift.
  final String? ref;
  final Lift? lift;

  /// The pieces the map cuts a piste into, the most telling one first. A single
  /// outline when the map knows it only as an area. Empty for the rest.
  final List<Piste> sections;
  final SkiPlace? place;
  final OwnPlace? own;

  Piste? get piste => sections.firstOrNull;

  /// Where a [place] or an [own] one is. Null for what has [lines] instead.
  GeoPoint? get at => place?.point ?? own?.at;

  /// What to show on the map. Empty for what is only a point.
  List<List<GeoPoint>> get lines => [
        if (lift != null) lift!.line,
        for (final s in sections) s.line,
      ];

  List<String> get areaIds => lift?.areaIds ?? piste?.areaIds ?? const [];

  /// Metres as the crow flies from [from] to the nearest part.
  double distanceFrom(GeoPoint from) => switch (at) {
        final at? => distanceM(from, at),
        _ => lines.map((line) => projectOnLine(from, line)!.distanceM).reduce(math.min),
      };
}

/// Finds lifts, pistes and places by name or number, without a network.
///
/// Umlauts and accents may be left out or written "ue", and small typos are
/// forgiven. Building it takes a moment for a large map, so keep it.
class MapSearch {
  /// [words] are the terms the reader sees for a thing beside its name, like
  /// "Hut" or "Chairlift". They can be searched too.
  MapSearch(SkiMap map, {List<OwnPlace> own = const [], List<String> Function(Find)? words})
      : _entries = [
          for (final find in [
            for (final place in own) Find._(FindKind.own, name: place.label, own: place),
            ..._finds(map),
          ])
            _Entry(find, [..._alsoCalled[find.kind]!, ...?words?.call(find)]),
        ];

  final List<_Entry> _entries;

  /// The best results first, those close to [near] before others that fit
  /// equally well. An empty [query] finds everything, own places first.
  List<Find> find(String query, {FindKind? kind, GeoPoint? near, int max = 40}) {
    final words = _wordsOf(query);
    final scored = <(double, Find)>[];
    for (final e in _entries) {
      if (kind != null && e.find.kind != kind) continue;
      final misfit = words.isEmpty ? 0.0 : e.misfit(words);
      if (misfit == null) continue;
      // Any distance decides between equals, but none makes up for a far better name.
      final km = near == null ? 0.0 : e.find.distanceFrom(near) / 1000;
      // Whoever saved a place means that one.
      final ahead = e.find.own == null ? 0 : words.isEmpty ? 1e6 : 1;
      scored.add((misfit - ahead + (words.isEmpty ? km : 2.5 * km / (km + 10)), e.find));
    }
    String title(Find f) => f.name ?? f.ref ?? '';
    scored.sort((a, b) =>
        a.$1 == b.$1 ? title(a.$2).compareTo(title(b.$2)) : a.$1.compareTo(b.$1));
    return [for (final (_, find) in scored.take(max)) find];
  }
}

/// Short words people type in any language of the app.
const _alsoCalled = {
  FindKind.hut: ['restaurant', 'hütte'],
  FindKind.toilets: ['wc', 'toilet', 'toilette', 'klo'],
  FindKind.lift: ['lift', 'bahn'],
  FindKind.piste: ['piste', 'abfahrt', 'run', 'slope', 'pista'],
  FindKind.own: <String>[],
};

Iterable<Find> _finds(SkiMap map) sync* {
  for (final l in map.lifts) {
    if (l.name != null || l.ref != null) {
      yield Find._(FindKind.lift, name: l.name, ref: l.ref, lift: l);
    }
  }
  yield* _pistes(map);
  for (final p in map.places) {
    final toilets = p.kind == PlaceKind.toilets;
    if (toilets || p.name != null) {
      yield Find._(toilets ? FindKind.toilets : FindKind.hut, name: p.name, place: p);
    }
  }
}

/// Sections with the same number, or without one with the same name, are one
/// piste where they lie together.
Iterable<Find> _pistes(SkiMap map) sync* {
  final numbered = <(String, String?), List<_Section>>{}, named = <(String, String?), List<_Section>>{};
  for (final p in map.pistes) {
    final area = p.areaIds.firstOrNull;
    for (final (:ref, :name) in _labels(p)) {
      final (key, alike) = ref != null ? (ref, numbered) : (name!, named);
      (alike[(key.toLowerCase(), area)] ??= []).add((piste: p, ref: ref, name: name));
    }
  }
  // Only a few sections of a piste may lack the number.
  final parts = [for (final sections in numbered.values) ..._together(sections)];
  for (final sections in named.values) {
    for (final part in _together(sections)) {
      final rest = parts
          .where((other) =>
              other.any((s) => s.name == part.first.name && s.piste.isArea == part.first.piste.isArea) &&
              other.any((s) => part.any((p) => _touch(s.piste, p.piste))))
          .firstOrNull;
      rest == null ? parts.add(part) : rest.addAll(part);
    }
  }
  final lines = {
    for (final part in parts)
      if (!part.first.piste.isArea)
        for (final s in part) ...[s.ref, s.name].nonNulls,
  };
  for (final part in parts) {
    final first = part.first;
    // Most areas are drawn around a piste that is there as a line as well.
    if (first.piste.isArea && (lines.contains(first.ref) || lines.contains(first.name))) continue;
    final ref = part.map((s) => s.ref).nonNulls.firstOrNull;
    final metres = <String, double>{};
    for (final (:piste, ref: _, :name) in part) {
      if (name != null) metres[name] = (metres[name] ?? 0) + lineLengthM(piste.line);
    }
    int own(Piste p) => p.ref == ref ? 0 : 1;
    yield Find._(
      FindKind.piste,
      ref: ref,
      name: metres.isEmpty
          ? null
          : metres.entries.reduce((a, b) => b.value > a.value ? b : a).key,
      sections: {for (final s in part) s.piste}.toList()
        ..sort((a, b) => own(a) != own(b)
            ? own(a) - own(b)
            : lineLengthM(b.line).compareTo(lineLengthM(a.line))),
    );
  }
}

typedef _Section = ({Piste piste, String? ref, String? name});

/// The numbers and names of a section. Where two pistes share it, the map has
/// "12, 11" and "Zeinisabfahrt, Zeiniswaldabfahrt".
List<({String? ref, String? name})> _labels(Piste piste) {
  List<String> split(String? text) => [
        for (final part in (text ?? '').split(RegExp('[,;]')))
          if (part.trim().isNotEmpty) part.trim(),
      ];
  final names = split(piste.name);
  final refs = split(piste.ref);
  if (refs.isEmpty && names.length == 1) {
    // "25" or "Piste 31 - Ascherhüttenabfahrt" instead of a number.
    final match = _numberInName.firstMatch(names.single);
    if (match != null) return [(ref: match[1], name: match[2])];
  }
  if (refs.isEmpty) return [for (final name in names) (ref: null, name: name)];
  return [
    for (final (i, ref) in refs.indexed)
      (ref: ref, name: names.length == refs.length ? names[i] : names.firstOrNull),
  ];
}

final _numberInName =
    RegExp(r'^(?:(?:piste|abfahrt|run)\s+)?(\d+(?:\s?[a-z])?)(?:\s*[-–:]\s*(.+))?$', caseSensitive: false);

/// Splits sections that are alike into those that lie together.
List<List<_Section>> _together(List<_Section> sections) {
  final left = [...sections], parts = <List<_Section>>[];
  while (left.isNotEmpty) {
    final part = [left.removeAt(0)];
    for (var i = 0; i < part.length; i++) {
      left.removeWhere((s) {
        final joins = _touch(s.piste, part[i].piste);
        if (joins) part.add(s);
        return joins;
      });
    }
    parts.add(part);
  }
  return parts;
}

/// Sections often leave a gap where another piste crosses.
bool _touch(Piste a, Piste b) {
  if (a.isArea != b.isArea) return false;
  bool near(GeoPoint p, List<GeoPoint> line) =>
      (projectOnLine(p, line)?.distanceM ?? double.infinity) < 300;
  return near(a.line.first, b.line) ||
      near(a.line.last, b.line) ||
      near(b.line.first, a.line) ||
      near(b.line.last, a.line);
}

class _Entry {
  _Entry(this.find, List<String> kindWords)
      : _names = [
          for (final name in [find.name, find.ref].nonNulls) _wordsOf(name),
        ],
        _kindWords = {for (final w in kindWords) ..._wordsOf(w)};

  final Find find;
  final List<List<String>> _names;
  final Set<String> _kindWords;

  /// How badly this fits, 0 for the very name; null when it does not at all.
  double? misfit(List<String> query) {
    var worst = 0.0, named = false;
    for (final q in query) {
      double? best;
      for (final name in _names) {
        for (final word in name) {
          final m = _misfit(q, word);
          if (m != null && m < (best ?? double.infinity)) best = m;
        }
      }
      if (best != null) named = true;
      if (best == null || best > 1) {
        if (_kindWords.any((w) => w == q || q.length > 2 && w.startsWith(q))) best = 1;
      }
      if (best == null) {
        worst = double.infinity;
        break;
      }
      worst = math.max(worst, best);
    }
    // More words than were asked for: "Alp" finds "Alp" before "Alp Trida".
    if (worst.isFinite && !(named && _names.any((n) => n.length <= query.length))) worst += 0.2;

    // "Versing Bahn" is the Versingbahn, and the other way round.
    final joined = query.join();
    for (final name in _names) {
      if (query.length == 1 && name.length == 1) continue;
      final m = _misfit(joined, name.join());
      if (m != null) worst = math.min(worst, m + 0.1);
    }
    return worst.isFinite ? worst : null;
  }
}

double? _misfit(String query, String word) {
  if (word == query) return 0;
  if (word.startsWith(query)) return 0.5;
  // "31" is neither in "131" nor a typo of "32".
  if (query.startsWith(RegExp('[0-9]'))) return null;
  if (query.length > 2 && word.contains(query)) return 1.5;
  final allowed = query.length < 4
      ? 0
      : query.length < 8
          ? 1
          : 2;
  if (allowed == 0 || word.length < query.length - allowed) return null;
  final typos = _typos(query, word);
  return typos <= allowed ? 1.5 + typos * 0.5 : null;
}

/// Letters to change, add, leave out or swap until [query] begins [word].
int _typos(String query, String word) {
  final end = math.min(word.length, query.length + 2);
  var before = <int>[], last = List.generate(end + 1, (i) => i);
  for (var i = 1; i <= query.length; i++) {
    final row = [i, ...List.filled(end, 0)];
    for (var j = 1; j <= end; j++) {
      final same = query[i - 1] == word[j - 1];
      row[j] = math.min(math.min(row[j - 1], last[j]) + 1, last[j - 1] + (same ? 0 : 1));
      if (i > 1 && j > 1 && query[i - 1] == word[j - 2] && query[i - 2] == word[j - 1]) {
        row[j] = math.min(row[j], before[j - 2] + 1);
      }
    }
    (before, last) = (last, row);
  }
  return last.reduce(math.min);
}

/// Lower case, without accents, and "ue" like "ü". What begins a name still
/// begins it afterwards.
List<String> _wordsOf(String text) {
  final plain = StringBuffer();
  for (final c in text.toLowerCase().split('')) {
    plain.write(_plain[c] ?? c);
  }
  return [
    for (final word in plain.toString().split(_separators))
      if (word.isNotEmpty) word.replaceAllMapped(_umlaut, (m) => m[1]!),
  ];
}

final _umlaut = RegExp('([aou])e');

/// Letters of other scripts stay.
final _separators = RegExp(r'''[\s!-/:-@\[-`{-~–—’‘“”„«»·•]+''');

final _plain = {
  for (final MapEntry(key: plain, value: letters) in const {
    'a': 'àáâãäåāă',
    'ae': 'æ',
    'c': 'çćč',
    'd': 'đď',
    'e': 'èéêëēěę',
    'g': 'ğ',
    'i': 'ìíîïī',
    'l': 'łľ',
    'n': 'ñńň',
    'o': 'òóôõöøō',
    'oe': 'œ',
    'r': 'řŕ',
    's': 'śšş',
    'ss': 'ß',
    't': 'ťț',
    'u': 'ùúûüūů',
    'y': 'ýÿ',
    'z': 'źżž',
    // Combining marks, for names written with a letter and a separate accent.
    '': '\u0300\u0301\u0302\u0303\u0308\u030a\u030c\u0327',
  }.entries)
    for (final letter in letters.split('')) letter: plain,
};
