import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/ui/map/map_style.dart';

Map<String, Map<String, Object?>> _layers({required bool faded}) => {
  for (final layer
      in (jsonDecode(buildMapStyle(dark: false, faded: faded)) as Map)['layers'] as List)
    (layer as Map)['id'] as String: layer.cast(),
};

void main() {
  test('faded sets pistes and lifts back and nothing else', () {
    final usual = _layers(faded: false), faded = _layers(faded: true);
    expect(faded.keys, usual.keys);
    const ski = {'pistes', 'steepness', 'lifts', 'stations', 'junctions'};
    for (final MapEntry(key: id, value: layer) in faded.entries) {
      ski.contains(layer['source'])
          ? expect(layer, isNot(usual[id]), reason: id)
          : expect(layer, usual[id], reason: id);
    }
    // At zoom 14 a piste is thinner than the usual width of a track.
    List<Object?> stops(String id) => (faded[id]!['paint'] as Map)['line-width'] as List;
    expect(stops('pistes')[stops('pistes').indexOf(14) + 1], lessThan(3.6));
    expect((faded['piste-rims']!['paint'] as Map)['line-opacity'], 0);
  });
}
