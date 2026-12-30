import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

void main() {
  const a = GeoPoint(47, 10), b = GeoPoint(47.004, 10), c = GeoPoint(47.004, 10.005);
  final map = SkiMap(
    areas: const [],
    lifts: const [],
    pistes: const [
      Piste(id: 'p', ref: '4', name: 'Panorama', difficulty: Difficulty.easy, line: [a, b, c]),
      Piste(id: 'q', name: 'Wide', difficulty: Difficulty.easy, line: [a, b, c], isArea: true),
    ],
  );
  PisteColors colorsOf(Difficulty d) => (color: d.name, casing: 'rim', ink: 'ink-${d.name}');
  Map<String, Object?> properties(GeoJsonFeature f) => f['properties']! as Map<String, Object?>;

  test('a piste has a number sign in its colour, and its name beside straight parts', () {
    final piste = properties(pisteFeatures(map, colorsOf).first);
    expect(piste['number'], '4');
    expect(piste['sign'], pisteSignImage('easy', 1));
    expect(piste['head'], pisteHeadImage('easy'));

    final names = pisteNameFeatures(map, colorsOf);
    expect(names, hasLength(2), reason: 'one on each side of the corner, none for the area');
    expect(properties(names.first), {'name': 'Panorama', 'color': 'ink-easy'});
  });

  test('an area is a closed ring', () {
    final geometry = pisteFeatures(map, colorsOf).last['geometry']! as Map<String, Object?>;
    final [ring as List<Object?>] = geometry['coordinates']! as List<Object?>;
    expect(geometry['type'], 'Polygon');
    expect(ring.first, ring.last);
  });

  test('only what is harder than one likes is pale', () {
    bool pale(Difficulty hardest) =>
        properties(pisteFeatures(map, colorsOf, hardest: hardest).first)['pale'] == true;
    expect(pale(Difficulty.novice), isTrue);
    expect(pale(Difficulty.easy), isFalse);
    expect(properties(pisteFeatures(map, colorsOf).first), isNot(contains('pale')));
    expect(
      properties(pisteNameFeatures(map, colorsOf, hardest: Difficulty.novice).first)['pale'],
      isTrue,
    );
    const unknown = Piste(id: 'u', difficulty: Difficulty.unknown, line: [a, b]);
    expect(isHarder(unknown, Difficulty.novice), isFalse);
    const rough =
        Piste(id: 'r', difficulty: Difficulty.easy, grooming: 'backcountry', line: [a, b]);
    expect(isHarder(rough, Difficulty.advanced), isTrue, reason: 'a ski route');
  });

  test('beside steepness colours, arrows and areas have none of their own', () {
    final [piste, area] = pisteFeatures(map, colorsOf, plain: true).map(properties).toList();
    expect(piste['head'], pisteHeadImage(Difficulty.advanced.name));
    expect(piste['sign'], pisteSignImage('easy', 1));
    expect(area['color'], Difficulty.unknown.name);
  });
}
