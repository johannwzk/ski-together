import 'geo.dart';
import 'network.dart';
import 'ski_map.dart';

/// A place where pistes branch, join or cross and one can change between them.
class Junction {
  const Junction(this.at, this.pistes);

  final GeoPoint at;

  /// Sections of one piste are listed one by one.
  final List<Piste> pistes;

  /// Up to three of the pistes that meet, by number if they have one: "5 / 7".
  /// Empty when the map knows neither numbers nor names.
  String get label => _namesOf(pistes).take(3).join(' / ');
}

/// Numbers first, in their order. Where several routes share the snow, the map lists the names of all.
Set<String> _namesOf(Iterable<Piste> pistes) => {
      ...{for (final piste in pistes) ...piste.refs}.toList()..sort(_byNumber),
      for (final piste in pistes)
        if (piste.refs.isEmpty) ...?piste.name?.split(',').map((name) => name.trim()),
    };

int _byNumber(String a, String b) {
  // Some areas list the names of their circuits among the numbers.
  int numberIn(String ref) => int.parse(_digits.stringMatch(ref) ?? '9999999999');
  final order = numberIn(a).compareTo(numberIn(b));
  return order != 0 ? order : a.compareTo(b);
}

final _digits = RegExp(r'\d{1,9}');

/// The junctions of a map, for showing them on it: one for every place with a
/// choice, none where a piste merely goes on under another name or is drawn twice.
List<Junction> findJunctions(SkiNetwork net) {
  const mergeM = 30.0, stationM = 40.0, sameNamesM = 150.0;
  final found = <({GeoPoint at, Set<int> pistes, int ways})>[];
  final asked = <int>{};
  for (final sample in net.crossings) {
    if (!asked.add(sample)) continue;
    final at = net.placeOfSample(sample);
    if (net.isNearStation(at, stationM)) continue;
    final around = net.pistesNear(at, 32)..removeWhere((piste, _) => _isScrap(net.map.pistes[piste]));
    final ways = _waysFrom(net, around);
    if (ways >= 3) found.add((at: at, pistes: around.keys.toSet(), ways: ways));
  }
  // Where several lie together, the one with the most ways stands for all.
  found.sort((a, b) => b.ways != a.ways
      ? b.ways.compareTo(a.ways)
      : b.pistes.length.compareTo(a.pistes.length));
  final kept = <({GeoPoint at, Set<int> pistes, Set<String> names})>[];
  for (final (:at, :pistes, ways: _) in found) {
    final names = _namesOf(pistes.map((p) => net.map.pistes[p]));
    var isNew = true;
    for (final other in kept) {
      final metres = distanceM(at, other.at);
      if (metres < mergeM) {
        other.pistes.addAll(pistes);
        other.names.addAll(names);
        isNew = false;
        break;
      }
      if (metres < sameNamesM && other.names.containsAll(names)) isNew = false;
    }
    if (isNew) kept.add((at: at, pistes: pistes, names: names));
  }
  return [
    for (final (:at, :pistes, names: _) in kept)
      Junction(at, [for (final p in pistes) net.map.pistes[p]]),
  ];
}

/// Links without a name that nobody would call a piste.
bool _isScrap(Piste piste) => piste.label == null && lineLengthM(piste.line) < 300;

/// How many ways lead to and from a place, given each piste's sample closest to
/// it. Pistes that run side by side count once.
int _waysFrom(SkiNetwork net, Map<int, int> samples) {
  const leastM = 40.0, lookM = 150.0, asideM = 35.0;
  final ways = <List<GeoPoint>>[];
  samples.forEach((piste, sample) {
    for (final (step, end) in [(-1, net.firstSampleOf(piste)), (1, net.lastSampleOf(piste))]) {
      final way = [net.placeOfSample(sample)];
      var metres = 0.0;
      for (var s = sample; s != end && metres < lookM; s += step) {
        way.add(net.placeOfSample(s + step));
        metres += distanceM(way[way.length - 2], way.last);
      }
      if (metres >= leastM) ways.add(way);
    }
  });
  ways.sort((a, b) => b.length.compareTo(a.length));
  final different = <List<GeoPoint>>[];
  for (final way in ways) {
    final isKnown = different
        .any((other) => way.every((p) => other.any((q) => distanceM(p, q) < asideM)));
    if (!isKnown) different.add(way);
  }
  return different.length;
}
