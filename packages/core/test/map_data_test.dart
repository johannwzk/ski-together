import 'dart:convert';

import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_map.dart';

void main() {
  test('cell keys work on both sides of zero', () {
    expect(mapCellKey(47.07, 10.48), '470_104');
    expect(mapCellKey(47.1, 10.3), '471_103');
    expect(mapCellKey(-39.24, 175.55), '-393_1755');
    expect(mapCellKey(39.6, -105.95), '396_-1060');
  });

  test('cells around a place start with its own and cover the radius', () {
    const p = GeoPoint(47.07, 10.48);
    final cells = mapCellsAround(p);
    expect(cells.first, '470_104');
    expect(cells, containsAll(['469_104', '471_104', '470_103', '470_105', '470_106']));
    expect(cells.length, lessThan(20));
    expect(mapCellsAround(p, radiusM: 100), ['470_104']);
  });

  test('a line belongs to cells it only passes through', () {
    final cells = mapCellsOfLine(const [GeoPoint(47.05, 10.39), GeoPoint(47.05, 10.61)]);
    expect(cells, {'470_103', '470_104', '470_105', '470_106'});
  });

  test('a map survives JSON', () {
    final map = SkiMap(areas: const [testArea], lifts: [
      Lift(
        id: 'w1',
        type: LiftType.gondola,
        line: [at(0, 0), at(3, 812.5, 1702.4)],
        name: 'Größe "7"',
        ref: 'A',
        durationS: 300,
        capacityPerHour: 1500,
        occupancy: 8,
        twoWay: true,
        areaIds: const ['area'],
      ),
    ], pistes: [
      Piste(
        id: 'w2',
        difficulty: Difficulty.freeride,
        line: const [GeoPoint(-39.2, -175.5), GeoPoint(-39.21, -175.51)],
        grooming: 'mogul',
        profile: const [2100.5, 2090.1, 2095],
        profileStepM: 23.87,
      ),
      piste('area piste', [at(0, 0), at(50, 0), at(0, 50), at(0, 0)], isArea: true),
    ]);
    final copy = decodeSkiMap(jsonDecode(jsonEncode(encodeSkiMap(map))) as Map<String, Object?>);

    expect(copy.areas.single.name, 'Testberg');
    expect(copy.areas.single.country, 'AT');
    final l = copy.lifts.single;
    expect((l.id, l.type, l.name, l.ref), ('w1', LiftType.gondola, 'Größe "7"', 'A'));
    expect((l.durationS, l.capacityPerHour, l.occupancy, l.twoWay), (300, 1500, 8, true));
    expect(l.areaIds, ['area']);
    expect(distanceM(l.top, map.lifts.single.top), lessThan(1));
    expect(l.top.ele, 1702.4);
    final p = copy.pistes.first;
    expect((p.difficulty, p.name, p.grooming, p.isArea), (Difficulty.freeride, null, 'mogul', false));
    expect(p.line.last, const GeoPoint(-39.21, -175.51));
    expect(p.profile, [2100.5, 2090.1, 2095]);
    expect(p.profileStepM, 23.87);
    expect(copy.pistes.last.isArea, isTrue);
  });

  test('places survive JSON, may be missing and may be of an unknown kind', () {
    final json = encodeSkiMap(SkiMap(areas: const [], lifts: const [], pistes: const [], places: [
      const SkiPlace(id: 'n3', kind: PlaceKind.hut, point: GeoPoint(47.5, 10, 1525), name: 'Alm'),
      const SkiPlace(id: 'w4', kind: PlaceKind.toilets, point: GeoPoint(47.5, 10, 1525)),
      const SkiPlace(id: 'n5', kind: PlaceKind.bar, point: GeoPoint(47.5, 10), name: 'Bar'),
      const SkiPlace(id: 'n6', kind: PlaceKind.cafe, point: GeoPoint(47.5, 10)),
    ]));
    (json['places']! as List).add(['n9', 'igloo', 47.5, 10]);
    SkiMap read(Object json) =>
        decodeSkiMap(jsonDecode(jsonEncode(json)) as Map<String, Object?>);

    expect(read(json).places.map((p) => (p.id, p.kind, p.point.lat, p.point.ele, p.name)), [
      ('n3', PlaceKind.hut, 47.5, 1525, 'Alm'),
      ('w4', PlaceKind.toilets, 47.5, 1525, null),
      ('n5', PlaceKind.bar, 47.5, null, 'Bar'),
      ('n6', PlaceKind.cafe, 47.5, null, null),
    ]);
    expect(mergeSkiMaps([read(json), read(json)]).places, hasLength(4));
    expect(read({...json}..remove('places')).places, isEmpty);
  });

  test('other versions and damaged geometry are refused', () {
    expect(() => decodeSkiMap({'v': 99}), throwsFormatException);
    expect(
        () => decodeSkiMap({
              'v': 1,
              'pistes': [
                {'i': 'x', 'g': '!'}
              ]
            }),
        throwsFormatException);
  });

  test('merging cells keeps shared features once', () {
    final a = mapOf(lifts: [lift('one', [at(0, 0), at(0, 500)])]);
    final b = mapOf(lifts: [...a.lifts, lift('two', [at(90, 0), at(90, 500)])]);
    final merged = mergeSkiMaps([a, b]);
    expect(merged.lifts.map((l) => l.id), ['one', 'two']);
    expect(merged.areas, hasLength(1));
  });
}
