import 'dart:convert';
import 'dart:io';

import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_map.dart';

void main() {
  final see = decodeSkiMap(
      jsonDecode(File('test/fixtures/see.json').readAsStringSync()) as Map<String, Object?>);

  String show(Find f) => [
        f.kind.name,
        ?f.ref,
        ?f.name,
      ].join(' ');
  List<String> found(MapSearch search, String query, {FindKind? kind}) =>
      [for (final f in search.find(query, kind: kind)) show(f)];

  group('on the real map of See', () {
    final search = MapSearch(see);

    test('finds by name while typing', () {
      expect(found(search, 'vers'), containsAll(['lift Versingbahn', 'piste 30 Versingabfahrt']));
      expect(found(search, 'VERSINGBAHN').first, 'lift Versingbahn');
      expect(found(search, 'versing bahn').first, 'lift Versingbahn');
      expect(found(search, 'furgler'), contains('lift Furglerblick'));
      expect(found(search, 'jochbahn'), contains('lift Medrigjochbahn'));
    });

    test('finds a piste by its number, whole and once', () {
      for (final query in ['12', 'piste 12', 'Abfahrt 12']) {
        expect(found(search, query).first, 'piste 12 Zeinisabfahrt', reason: query);
      }
      final piste = search.find('12').first;
      expect(piste.sections.length, greaterThan(4));
      expect(piste.piste!.ref, '12');
      expect(found(search, '3').first, 'piste 3 Brückenschuss');
      expect(found(search, '31').where((f) => f.startsWith('piste 31')), hasLength(1));
      expect(found(search, '2'), isNot(contains(startsWith('piste 12'))));
    });

    test('forgives umlauts and typos', () {
      for (final query in ['Übungswiese', 'ubungswiese', 'uebungswiese', 'Übungswise']) {
        expect(found(search, query).first, 'piste 16 Übungswiese', reason: query);
      }
      for (final query in ['versingban', 'vresingbahn', 'fersingbahn', 'versinggbahn']) {
        expect(found(search, query).first, 'lift Versingbahn', reason: query);
      }
      expect(found(search, 'xylophon'), isEmpty);
    });

    test('an empty search lists what is near', () {
      final top = see.lifts.firstWhere((l) => l.name == 'Versingbahn').top;
      final near = search.find('', kind: FindKind.lift, near: top);
      expect(near, hasLength(see.lifts.length));
      expect(near.first.name, 'Versingbahn');
    });
  });

  test('places are found by name, by kind and by the words of the reader', () {
    final search = MapSearch(
      mapOf(places: [
        SkiPlace(id: 'a', kind: PlaceKind.hut, point: at(0, 0), name: 'Mörderhütte'),
        SkiPlace(id: 'b', kind: PlaceKind.toilets, point: at(900, 0)),
        SkiPlace(id: 'c', kind: PlaceKind.toilets, point: at(100, 0)),
        SkiPlace(id: 'd', kind: PlaceKind.cafe, point: at(0, 0)),
      ]),
      words: (f) => [if (f.kind == FindKind.toilets) 'Servizi'],
    );
    expect(found(search, 'moerder'), ['hut Mörderhütte']);
    expect(found(search, 'wc'), ['toilets', 'toilets']);
    expect(search.find('servizi', near: at(0, 0)).first.place!.id, 'c');
    expect(found(search, 'hutte'), ['hut Mörderhütte'], reason: 'a café without a name is no use');
  });

  test('own places come first until something is typed', () {
    final search = MapSearch(
      mapOf(places: [
        SkiPlace(id: 'a', kind: PlaceKind.hut, point: at(0, 0), name: 'Bankhütte'),
      ]),
      own: [OwnPlace(at(5000, 0), 'Bank')],
    );
    expect(search.find('', near: at(0, 0)).map((f) => f.kind), [FindKind.own, FindKind.hut]);
    expect(found(search, 'bankhu'), ['hut Bankhütte']);
    expect(search.find('bank', near: at(0, 0)).first.own!.label, 'Bank');
  });

  test('an area only counts where the piste is not there as a line', () {
    Piste piste(String id, String name, {bool isArea = false}) => Piste(
        id: id,
        name: name,
        difficulty: Difficulty.easy,
        areaIds: const [],
        isArea: isArea,
        line: [at(0, 500), at(0, 0), if (isArea) at(50, 0)]);
    final search = MapSearch(mapOf(pistes: [
      piste('a', 'Sonnenhang', isArea: true),
      piste('b', 'Sonnenhang'),
      piste('c', 'Übungshang', isArea: true),
    ]));
    expect(search.find('sonnenhang').single.piste!.id, 'b');
    expect(search.find('ubungshang').single.piste!.isArea, isTrue);
  });

  test('without a position, equals come by name', () {
    final search = MapSearch(mapOf(places: [
      for (final name in ['Zirbenalm', 'Alpalm', 'Moosalm'])
        SkiPlace(id: name, kind: PlaceKind.hut, point: at(0, 0), name: name),
    ]));
    expect(found(search, ''), ['hut Alpalm', 'hut Moosalm', 'hut Zirbenalm']);
  });

  test('the same number in two areas gives two pistes, the near one first', () {
    Piste five(String id, String area, double x) => Piste(
        id: id, ref: '5', difficulty: Difficulty.easy, areaIds: [area], line: [at(x, 500), at(x, 0)]);
    final search = MapSearch(mapOf(pistes: [five('far', 'b', 9000), five('near', 'a', 0)]));
    expect([for (final f in search.find('5', near: at(100, 0))) f.piste!.id], ['near', 'far']);
    expect(search.find('5', near: at(8000, 0)).first.piste!.id, 'far');
  });
}
