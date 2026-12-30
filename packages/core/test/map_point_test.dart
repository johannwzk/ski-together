import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_map.dart';

/// "main" leads from the lift's top to its bottom. "branch" turns off it halfway
/// and "cross" goes over both further down. "field" is a wide area beside them.
final _lift = lift('lift', [at(0, 0), at(0, 1200)]);
final _main = _numbered('1', [at(20, 1190), at(200, 700), at(20, 10)]);
final _branch = _numbered('2', [at(200, 700), at(700, 300), at(900, 0)]);
final _cross = _numbered('3', [at(-300, 420), at(100, 350), at(1100, 200)]);
final _field = piste('field', [at(1500, 600), at(1900, 600), at(1900, 0), at(1500, 0), at(1500, 600)],
    isArea: true);
const _hut = SkiPlace(id: 'hut', kind: PlaceKind.hut, point: GeoPoint(47.0063, 10.0040), name: 'Hut');

Piste _numbered(String ref, List<GeoPoint> line) => Piste(
    id: ref, ref: ref, difficulty: Difficulty.easy, line: line, areaIds: const ['area']);

void main() {
  final map =
      mapOf(lifts: [_lift], pistes: [_main, _branch, _cross, _field], places: const [_hut]);
  final router = SkiRouter(map);

  group('junctions', () {
    test('are where pistes branch or cross, with the names of those that meet', () {
      final found = {for (final j in router.mapJunctions) j.label: j.at};
      expect(found.keys, unorderedEquals(['1 / 2', '1 / 3', '2 / 3']));
      expect(distanceM(found['1 / 2']!, at(200, 700)), lessThan(20));
    });

    test('are not where a piste goes on under another name, nor at a station', () {
      final router = SkiRouter(mapOf(lifts: [
        _lift
      ], pistes: [
        _numbered('4', [at(0, 1200), at(300, 700)]),
        _numbered('5', [at(300, 700), at(20, 10)]),
        _numbered('6', [at(0, 1200), at(-400, 600)]),
      ]));
      expect(router.mapJunctions, isEmpty);
    });

    test('close together are one', () {
      final router = SkiRouter(mapOf(lifts: [
        _lift
      ], pistes: [
        _main,
        _branch,
        _numbered('7', [at(192, 680), at(-300, 500), at(-600, 100)]),
      ]));
      expect(router.mapJunctions, hasLength(1));
      expect(router.mapJunctions.single.label, '1 / 2 / 7');
    });

    test('have at most three names, numbers first', () {
      Piste named(String id, {String? ref, String? name}) => Piste(
          id: id, difficulty: Difficulty.easy, line: const [], ref: ref, name: name);
      final junction = Junction(at(0, 0), [
        named('a', name: 'Talabfahrt, Family run'),
        named('b', ref: 'Round tour, 12'),
        named('c', ref: '7'),
        named('c', ref: '7a'),
        named('d'),
      ]);
      expect(junction.label, '7 / 7a / 12');
      expect(Junction(at(0, 0), junction.pistes.take(2).toList()).label,
          '12 / Round tour / Talabfahrt');
      expect(Junction(at(0, 0), [named('d')]).label, '');
    });
  });

  group('a tap', () {
    MapPoint tap(double x, double y, {double reachM = 40, double? junctionM}) =>
        router.pointAt(at(x, y), reachM: reachM, junctionM: junctionM);

    test('finds the exact point on a piste', () {
      final point = tap(120, 900);
      expect(point.kind, MapPointKind.piste);
      expect(point.piste?.id, '1');
      expect(point.label, '1');
      expect(projectOnLine(point.at, _main.line)!.distanceM, lessThan(0.5));
      expect(distanceM(point.at, at(120, 900)), lessThan(15));
      expect(point.nearJunction, isNull);
    });

    test('finds stations, huts and junctions rather than the piste beside them', () {
      final station = tap(3, 1185);
      expect((station.kind, station.lift?.id, station.atTop), (MapPointKind.station, 'lift', true));
      expect(tap(195, 690).kind, MapPointKind.junction);
      final hut = router.pointAt(_hut.point, reachM: 40);
      expect((hut.kind, hut.label), (MapPointKind.place, 'Hut'));
    });

    test('knows how far junctions reach', () {
      expect(tap(185, 660, junctionM: 0).kind, MapPointKind.piste);
      expect(tap(185, 660, junctionM: 0).nearJunction, isNull);
      expect(tap(185, 660, junctionM: 60).nearJunction?.label, '1 / 2');
    });

    test('may be under a lift, on an area or nowhere', () {
      expect(tap(5, 500).kind, MapPointKind.lift);
      final area = tap(1700, 300);
      expect((area.kind, area.piste?.id), (MapPointKind.piste, 'field'));
      expect(distanceM(area.at, at(1700, 300)), lessThan(1));
      final free = tap(-700, 900);
      expect(free.kind, MapPointKind.free);
      expect(distanceM(free.at, at(-700, 900)), 0);
    });
  });
}
