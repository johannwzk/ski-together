import 'dart:convert';
import 'dart:io';

import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

void main() {
  final json = jsonDecode(File('../../app/assets/patrol.json').readAsStringSync()) as Map;
  final entries = (json['patrols'] as List).cast<Map<String, Object?>>();
  final list = SkiPatrolList.fromJson(json);

  List<String> at(double lat, double lon, {List<SkiPatrol> own = const []}) => [
    for (final p in patrolsAt(GeoPoint(lat, lon), known: list.patrols, own: own)) p.name,
  ];

  group('the published list', () {
    test('has no entry that the app would drop', () {
      expect(list.patrols, hasLength(entries.length));
      expect(list.version, greaterThan(20270000));
      expect({for (final p in list.patrols) p.id}, hasLength(entries.length));
    });

    test('says for each number where it stands, in which words and since when', () {
      for (final p in list.patrols.where((p) => p.number != null)) {
        expect(p.number, matches(RegExp(r'^\+(33|39|41|43|49) [0-9 \-]+$')), reason: p.name);
        expect(p.dial!.length, inInclusiveRange(11, 15), reason: p.name);
        expect(p.source, startsWith('https://'), reason: p.name);
        expect(p.seen!.isAfter(DateTime(2026, 12)), isTrue, reason: p.name);
        final entry = entries.firstWhere((e) => e['name'] == p.name);
        expect(entry['says'], isNotEmpty, reason: p.name);
      }
    });

    test('has no number twice, and none that is an emergency number of a country', () {
      final dials = [for (final p in list.patrols) ?p.dial];
      expect(dials.toSet(), hasLength(dials.length));
      for (final dial in dials) {
        expect([
          '112',
          '140',
          '144',
          '1414',
          '118',
          '117',
          '15',
          '18',
        ], isNot(contains(dial.replaceFirst(RegExp(r'^\+\d\d'), ''))));
      }
    });
  });

  group('whom to call', () {
    test('the patrol of the place', () {
      for (final (name, lat, lon) in [
        ('See', 47.056, 10.497),
        ('Kappl', 47.075, 10.345),
        ('Galtür', 46.975, 10.17),
        ('Ischgl', 47.005, 10.30),
        ('Samnaun', 46.946, 10.358),
        ('St. Anton, St. Christoph', 47.142, 10.25),
        ('Lech Zürs', 47.205, 10.14),
        ('Serfaus', 47.014, 10.50),
        ('Fiss-Ladis', 47.07, 10.64),
        ('Parsenn', 46.835, 9.81),
        ('Jakobshorn', 46.77, 9.855),
        ('Pischa', 46.809, 9.917),
        ('Rinerhorn', 46.74, 9.80),
        ('Madrisa', 46.91, 9.86),
        ('Zermatt', 46.01, 7.77),
        ('Thyon', 46.178, 7.38),
        ('Courchevel', 45.41, 6.63),
        ('Val Thorens', 45.295, 6.575),
        ("Val d'Isère", 45.43, 7.0),
        ("Alpe d'Huez", 45.09, 6.06),
        ('Flaine', 45.995, 6.70),
      ]) {
        expect(at(lat, lon).firstOrNull, name, reason: name);
      }
    });

    test('nobody far from all of them, and not the neighbours where no number is known', () {
      expect(at(48.14, 11.58), isEmpty, reason: 'Munich');
      expect(at(47.135, 9.93), isEmpty, reason: 'Montafon valley');
      expect(at(45.465, 6.90), isEmpty, reason: 'Tignes');
      expect(at(45.90, 7.64), isEmpty, reason: 'Cervinia');
      expect(at(46.10, 7.24), isEmpty, reason: 'Verbier');
    });

    SkiPatrol patrol(String name, double lon, {String? number = '+43 1 234567', String? id}) =>
        SkiPatrol(id: id ?? name, name: name, number: number, points: [GeoPoint(47, lon)]);
    List<String?> call(double lon, List<SkiPatrol> known, [List<SkiPatrol> own = const []]) => [
      for (final p in patrolsAt(GeoPoint(47, lon), known: known, own: own)) p.number,
    ];

    test('both on a ridge between two, the nearer first', () {
      // 0.01 degrees are 758 m here.
      final both = [patrol('A', 10, number: '111111'), patrol('B', 10.02, number: '222222')];
      expect(call(10.008, both), ['111111', '222222']);
      expect(call(10.012, both), ['222222', '111111']);
      expect(call(10.001, both), ['111111']);
      expect(call(10.05, both), isEmpty);
    });

    test('the number somebody typed in comes first, and does not hide the built-in one', () {
      final known = [patrol('A', 10, number: '111111')];
      expect(call(10, known, [patrol('A', 10, number: '333333')]), ['333333', '111111']);
      expect(call(10, known, [patrol('A', 10, number: '11 11 11')]), ['11 11 11']);
      expect(call(10, [patrol('A', 10, number: null)], [patrol('A', 10)]), ['+43 1 234567']);
    });
  });

  group('the area to type in a number for', () {
    Lift lift(String id, double lon, List<String> areas) => Lift(
      id: id,
      type: LiftType.chairLift,
      line: [GeoPoint(47, lon), GeoPoint(47.01, lon)],
      areaIds: areas,
    );
    SkiArea area(String id) => SkiArea(id: id, name: 'Name $id', center: const GeoPoint(47, 10));
    final map = SkiMap(
      areas: [area('all'), area('a'), area('b')],
      lifts: [
        lift('1', 10, ['all', 'a']),
        lift('2', 10.1, ['all', 'b']),
        lift('3', 10.2, []),
      ],
      pistes: const [],
    );

    test('is the smallest one of the nearest lift', () {
      final here = patrolAreaAt(const GeoPoint(47.005, 10.005), known: const [], map: map)!;
      expect((here.id, here.name, here.number), ('a', 'Name a', null));
      expect(here.points.length, inInclusiveRange(3, 4));
      expect(patrolAreaAt(const GeoPoint(47, 10.1), known: const [], map: map)!.id, 'b');
      expect(patrolAreaAt(const GeoPoint(47, 10.05), known: const [], map: map), isNull);
      expect(patrolAreaAt(const GeoPoint(47, 10.2), known: const [], map: map), isNull);
      expect(patrolAreaAt(const GeoPoint(47, 10), known: const []), isNull);
    });

    test('is the part of it that the list knows', () {
      SkiPatrol part(String name, double lon, String area) =>
          SkiPatrol(id: name, name: name, areas: [area], points: [GeoPoint(47, lon)]);
      final known = [part('West', 9.99, 'a'), part('East', 10.01, 'a'), part('Other', 10, 'b')];
      const here = GeoPoint(47, 10.004);
      expect(patrolAreaAt(here, known: known, map: map)!.name, 'East');
      expect(patrolAreaAt(here, known: known)!.name, 'Other', reason: 'without a map');
    });
  });

  test('numbers as people write them', () {
    expect(dialled('+41 (0)81 417 66 60'), '+41814176660');
    expect(dialled('+43 5446 2352-223'), '+4354462352223');
    expect(dialled('0043 (0)1 234 567'), '00431234567');
    // In Italy the 0 belongs to the number, and within a country it does everywhere.
    expect(dialled('+39 (0)471 123 456'), '+390471123456');
    expect(dialled('(0)81 417 66 60'), '0814176660');
    for (final good in ['144', '05444/606 600', '+39 0165 123456', '081 417 66 60']) {
      expect(looksLikePatrolNumber(good), isTrue, reason: good);
    }
    for (final bad in ['', '12', 'Pistenrettung', '112 or 140', '+', '1+23', '1234567890123456']) {
      expect(looksLikePatrolNumber(bad), isFalse, reason: bad);
    }
  });

  test('a list for newer apps is refused, a faulty entry is left out', () {
    Map<String, Object?> good() => entries.first;
    expect(() => SkiPatrolList.fromJson({...json, 'v': 2}), throwsFormatException);
    expect(() => SkiPatrolList.fromJson([]), throwsFormatException);
    final some = SkiPatrolList.fromJson({
      'v': 1,
      'version': 3,
      'patrols': [
        good(),
        {...good(), 'number': 'call us'},
        {...good()}..remove('name'),
        {...good(), 'points': ''},
        {...good(), 'points': '§'},
        {...good()}..remove('points'),
        'x',
      ],
    });
    expect(some.patrols, hasLength(1));
  });

  test('survives being stored', () {
    final p = list.patrols.first;
    final again = SkiPatrol.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map<String, Object?>);
    expect(again.toJson(), p.toJson());
  });
}
