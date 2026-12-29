import 'dart:convert';
import 'dart:io';

import 'package:map_data/build.dart';
import 'package:map_data/convert.dart';
import 'package:map_data/places.dart';
import 'package:map_data/rails.dart';
import 'package:map_data/sections.dart';
import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

Json source(String id, [String type = 'openstreetmap']) => {'id': id, 'type': type};

Json skiArea(String id, List<String> activities) => {
      'properties': {'id': id, 'activities': activities},
    };

Json feature(Json properties, List<Object?> coordinates, [String type = 'LineString']) => {
      'geometry': {'type': type, 'coordinates': coordinates},
      'properties': {
        'id': 'hash',
        'status': 'operating',
        'sources': [source('way/7')],
        'skiAreas': [
          skiArea('hashA', ['downhill'])
        ],
        ...properties,
      },
      'type': 'Feature',
    };

const up = [
  [10.4, 47.0, 1000],
  [10.4, 47.01, 1300.4],
];
final down = up.reversed.toList();
const areaIds = {'hashA': 'w1'};

void main() {
  test('lifts run uphill unless tagged as one-way', () {
    Lift? lift(Json p, List<Object?> line) => convertLift(feature({'liftType': 'gondola', ...p}, line), areaIds);
    expect(lift({}, up)!.top.ele, 1300.4);
    expect(lift({}, down)!.top.ele, 1300.4);
    expect(lift({'oneway': true}, down)!.top.ele, 1000);
    expect(lift({}, up)!.twoWay, isTrue);
    expect(lift({'liftType': 'chair_lift'}, up)!.twoWay, isFalse);
    expect(lift({}, up)!.areaIds, ['w1']);
  });

  test('closed, private and purely nordic lifts are left out', () {
    Lift? lift(Json p) => convertLift(feature({'liftType': 'platter', ...p}, up), areaIds);
    expect(lift({'status': 'disused'}), isNull);
    expect(lift({'access': 'private'}), isNull);
    expect(lift({'skiAreas': [skiArea('x', ['nordic'])]}), isNull);
    expect(lift({'skiAreas': []}), isNotNull);
  });

  group('rails', () {
    // Points in thousandths of a degree north and east, 20 m up for each to the north.
    Lift piece(int id, List<(int, int)> points, {String name = 'Bahn', int? seconds}) => convertLift(
        feature({
          'liftType': 'funicular',
          'name': name,
          'sources': [source('way/$id')],
          'duration': seconds,
        }, [
          for (final (lat, lon) in points) [10 + lon / 1000, 47 + lat / 1000, 1000 + 20 * lat],
        ]),
        areaIds)!;

    test('pieces of one railway become one lift, without loops and sidings', () {
      final joined = joinRails([
        piece(9, [(4, 0), (5, 1), (6, 0)]),
        piece(8, [(6, 0), (5, 0), (4, 0)], seconds: 300),
        piece(5, [(2, 0), (0, 0)]),
        piece(7, [(2, 0), (4, 0)], seconds: 300),
        piece(6, [(10, 0), (6, 0)], seconds: 300),
        piece(4, [(6, 0), (6, 1)]),
      ]);
      final lift = joined.single;
      expect(lift.id, 'w4');
      expect([for (final p in lift.line) ((p.lat - 47) * 1000).round()], [0, 2, 4, 5, 6, 10]);
      expect(lift.line.every((p) => p.lon == 10), isTrue);
      expect(lift.durationS, 300);
      expect(lift.twoWay, isTrue);
    });

    test('another name or no contact means another railway', () {
      final pieces = [
        piece(1, [(0, 0), (2, 0)]),
        piece(2, [(2, 0), (4, 0)], name: 'Upper'),
        piece(3, [(5, 0), (7, 0)]),
      ];
      expect(joinRails(pieces).map((l) => l.id), unorderedEquals(['w1', 'w2', 'w3']));
    });
  });

  test('sections of a gondola share the time for the whole way', () {
    // From one height to another in thousandths of a degree north, 111 m each.
    Lift section(int from, int to, int? seconds) => convertLift(
        feature({
          'liftType': 'gondola',
          'occupancy': 8,
          'duration': seconds,
          'sources': [source('way/$from')],
        }, [
          for (final lat in [from, to]) [10, 47 + lat / 1000, 1000 + 20 * lat],
        ]),
        areaIds)!;
    List<int?> times(List<Lift> lifts) => [for (final l in shareRideTimes(lifts)) l.durationS];

    final [lower!, upper!] = times([section(0, 15, 900), section(16, 34, 900)]);
    expect(lower + upper, closeTo(900, 1));
    expect(lower, inInclusiveRange(390, 430));
    expect(times([section(0, 15, 330), section(16, 34, 330)]), [330, 330],
        reason: 'as fast as usual, each on its own');
    expect(times([section(0, 15, 900), section(18, 34, 900)]), [900, 900],
        reason: 'the next one starts elsewhere');
    expect(times([section(0, 15, 900), section(16, 34, 600), section(34, 40, null)]),
        [900, 600, null]);
  });

  test('impossible ride times are dropped', () {
    int? duration(num s) => convertLift(feature({'duration': s}, up), areaIds)!.durationS;
    expect(duration(300), 300);
    expect(duration(5), isNull);
  });

  test('pistes run downhill together with their profile', () {
    final piste = convertRun(
        feature({
          'uses': ['skitour'],
          'name': ' ',
          'elevationProfile': {'heights': [1000, 1150, 1300.4], 'resolution': 556.0},
        }, up),
        areaIds)!;
    expect(piste.line.first.ele, 1300.4);
    expect(piste.profile, [1300.4, 1150, 1000]);
    expect(piste.difficulty, Difficulty.freeride);
    expect(piste.name, isNull);
  });

  test('only skiing uses are kept', () {
    Piste? run(List<String> uses) => convertRun(feature({'uses': uses}, down), areaIds);
    expect(run(['nordic', 'hike']), isNull);
    expect(run(['sled']), isNull);
    expect(run(['downhill', 'sled']), isNotNull);
  });

  test('polygons keep their outer ring', () {
    final ring = [...up, [10.41, 47.0, 1000], up.first];
    final piste = convertRun(feature({'uses': ['downhill']}, [ring], 'Polygon'), areaIds)!;
    expect(piste.isArea, isTrue);
    expect(piste.line, hasLength(4));
  });

  test('ids come from OpenStreetMap, the lowest way first', () {
    String id(List<Json> sources) => stableId({'id': 'hash', 'sources': sources});
    expect(id([source('relation/3'), source('way/20'), source('way/9')]), 'w9');
    expect(id([source('6048', 'skimap.org'), source('relation/3')]), 'r3');
    expect(id([source('6048', 'skimap.org')]), 's6048');
    expect(id([]), 'hash');
  });

  Json exported(String id, Json tags, List<double> at) => {
    'type': 'Feature',
    'id': id,
    'geometry': {'type': 'Point', 'coordinates': at},
    'properties': tags,
  };

  test('places get their kind and their OpenStreetMap id', () {
    SkiPlace? place(Json tags, [String id = 'n1']) => convertPlace(exported(id, tags, [10.4, 47.0]));
    expect(place({'tourism': 'alpine_hut', 'amenity': 'restaurant'})!.kind, PlaceKind.hut);
    expect(place({'amenity': 'pub', 'name': 'Zum Lift'})!.kind, PlaceKind.bar);
    expect(place({'amenity': 'toilets', 'access': 'private'}), isNull);
    expect(place({'tourism': 'wilderness_hut'}), isNull);
    expect(place({'amenity': 'cafe'}, 'a20')!.id, 'w10');
    expect(place({'amenity': 'cafe'}, 'a21')!.id, 'r10');
  });

  group('of the places', () {
    // A piste straight down the slope at 10.4° E; 0.001° are 111 m north and 76 m east.
    final slope = Piste(
        id: 'p', difficulty: Difficulty.easy, line: const [GeoPoint(47.05, 10.4, 1500), GeoPoint(47, 10.4, 1000)]);
    SkiPlace place(String name, double lat, double lon, [PlaceKind kind = PlaceKind.restaurant]) =>
        SkiPlace(id: name, kind: kind, point: GeoPoint(lat, lon), name: name);
    List<SkiPlace> kept(List<SkiPlace> places, Piste piste) {
      final layer = PlaceLayer();
      for (final p in places) {
        layer.add(p, '');
      }
      layer.seePiste(piste);
      return [for (final k in layer.kept()) k.place];
    }

    test('those beside a piste stay, with its elevation', () {
      final found = kept([place('near', 47.025, 10.4015), place('far', 47.025, 10.4025)], slope);
      expect(found.single.name, 'near');
      expect(found.single.point.ele, closeTo(1250, 1));
    });

    test('only those right at the piste stay in a village', () {
      final village = [for (var i = 0; i < 8; i++) place('v$i', 47.0 + i * 0.0001, 10.401)];
      final found = kept([...village, place('at the piste', 47.0002, 10.4002)], slope);
      expect(found.single.name, 'at the piste');
    });

    test('touring routes only count for huts', () {
      final tour = Piste(id: 't', difficulty: Difficulty.freeride, line: slope.line);
      final found = kept([
        place('hut', 47.025, 10.4, PlaceKind.hut),
        place('village inn', 47.001, 10.4),
      ], tour);
      expect(found.single.name, 'hut');
    });

    test('one that is mapped twice stays once', () {
      expect(kept([place('Alm', 47.02, 10.4), place('Alm', 47.0201, 10.4)], slope), hasLength(1));
    });
  });

  test('a build writes cells, areas and meta data', () async {
    final dir = await Directory.systemTemp.createTemp('map_data_test');
    addTearDown(() => dir.delete(recursive: true));
    void write(String name, List<Json> features) => File('${dir.path}/$name.geojson').writeAsStringSync(
        '{"type": "FeatureCollection", "features":[\n${features.map(jsonEncode).join('\n,\n')}\n]}\n');
    write('ski_areas', [
      feature({'id': 'hashA', 'name': 'Berg', 'activities': ['downhill'], 'places': []}, [10.4, 47.0], 'Point'),
    ]);
    final city = [
      [2.0, 41.0, 5],
      [2.0, 41.01, 100],
    ];
    write('lifts', [
      feature({'liftType': 'gondola'}, up),
      feature({'liftType': 'funicular', 'skiAreas': []}, city),
    ]);
    const long = [
      [10.45, 47.15, 1500],
      [10.45, 47.05, 1000],
    ];
    write('runs', [
      feature({'uses': ['downhill']}, long),
      feature({'uses': ['downhill']}, down),
    ]);

    final hut = jsonEncode(exported('n5', {'tourism': 'alpine_hut', 'name': 'Alm'}, [10.4501, 47.12]));
    final inn = jsonEncode(exported('n6', {'amenity': 'pub', 'name': 'Inn'}, [10.48, 47.12]));
    final places = File('${dir.path}/places.geojsonseq')..writeAsStringSync('$hut\n$inn\n');

    final out = Directory('${dir.path}/out');
    final report = await buildMapData(dir, out);
    expect(report.cells, 2);
    SkiMap cell(String key) => decodeSkiMap(
        jsonDecode(File('${out.path}/cells/$key.json').readAsStringSync()) as Map<String, Object?>);
    expect(cell('470_104').pistes.map((p) => p.id), unorderedEquals(['w7', 'w7-2']));
    expect(cell('471_104').pistes.single.id, 'w7-2');
    expect(cell('471_104').places.single.name, 'Alm');
    expect(cell('470_104').places, isEmpty);
    expect(File('${out.path}/places.geojsonseq').readAsStringSync(), '$hut\n');
    expect(cell('470_104').areas.single.name, 'Berg');
    final areas = jsonDecode(File('${out.path}/areas.json').readAsStringSync()) as Map<String, Object?>;
    expect(decodeSkiAreas(areas).single.id, 'w7');

    places.deleteSync();
    expect((await buildMapData(dir, out)).cells, 2);
    expect(cell('471_104').places, isEmpty);
    expect(cell('471_104').pistes, isNotEmpty);
  });
}
