import 'dart:convert';
import 'dart:io';

import 'package:map_data/build.dart';
import 'package:map_data/convert.dart';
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

    final out = Directory('${dir.path}/out');
    final report = await buildMapData(dir, out);
    expect(report.cells, 2);
    SkiMap cell(String key) => decodeSkiMap(
        jsonDecode(File('${out.path}/cells/$key.json').readAsStringSync()) as Map<String, Object?>);
    expect(cell('470_104').pistes.map((p) => p.id), unorderedEquals(['w7', 'w7-2']));
    expect(cell('471_104').pistes.single.id, 'w7-2');
    expect(cell('470_104').areas.single.name, 'Berg');
    final areas = jsonDecode(File('${out.path}/areas.json').readAsStringSync()) as Map<String, Object?>;
    expect(decodeSkiAreas(areas).single.id, 'w7');
  });
}
