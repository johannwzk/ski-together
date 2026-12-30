import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/map/map_data_controller.dart';
import 'package:skitogether/map/map_repository.dart';
import 'package:skitogether/map/map_server.dart';
import 'package:skitogether/map/offline_area.dart';
import 'package:skitogether/map/offline_map.dart';
import 'package:skitogether/map/region_store.dart';
import 'package:skitogether/ui/map/map_style.dart';

import 'helpers.dart';

const _here = GeoPoint(46.8, 9.8);
const _farAway = GeoPoint(45.9, 7.7);

Lift _lift(String area, GeoPoint at, int i) => Lift(
  id: '$area$i',
  name: 'Lift $i',
  type: LiftType.chairLift,
  line: [GeoPoint(at.lat + i * 0.01, at.lon), GeoPoint(at.lat + i * 0.01 + 0.01, at.lon + 0.01)],
  areaIds: [area],
);

SkiMap _map() => SkiMap(
  areas: [
    for (final (id, at) in [('big', _here), ('small', _here), ('far', _farAway)])
      SkiArea(id: id, name: id, center: at),
  ],
  lifts: [
    for (var i = 0; i < 5; i++) _lift('big', _here, i),
    _lift('small', _here, 0),
    for (var i = 0; i < 3; i++) _lift('far', _farAway, i),
  ],
  pistes: const [],
);

class _Regions implements RegionStore {
  final regions = <int>{};
  final styles = <String>[];
  StreamController<(double, int)>? running;
  int _next = 1;
  int size = 21400000;

  @override
  Stream<(double, int)> download(OfflineArea area, String styleUrl, void Function(int) onId) {
    regions.add(_next);
    onId(_next++);
    http.read(Uri.parse(styleUrl)).then(styles.add);
    return (running = StreamController()).stream;
  }

  @override
  Future<int> sizeOf(int id) async => size;

  @override
  Future<void> deleteAllBut(int? id) async => regions.removeWhere((r) => r != id);
}

class _MapData extends CachedMapDataController {
  _MapData(AppDb db, MapRepository maps) : super(db: db, maps: maps);

  @override
  final view = ValueNotifier(MapDataView(status: MapDataStatus.ready, map: _map()));
}

class _Recorder extends Fake implements RecorderController {
  @override
  final live = ValueNotifier(const LiveSnapshot(status: RecorderStatus.idle));
}

class _Group extends Fake implements GroupController {
  @override
  final view = ValueNotifier(const GroupView());
}

void main() {
  late AppDb db;
  late _Regions regions;
  late String dir;
  late DateTime clock;
  late bool online;
  late int asked;
  late String tiles;
  late bool full;
  var status = 200;

  KeptMapController start({Duration stallLimit = const Duration(seconds: 60)}) {
    final client = MockClient((request) async {
      asked++;
      return http.Response(
        jsonEncode({
          'tiles': [tiles],
        }),
        status,
      );
    });
    final c = KeptMapController(
      db: db,
      regions: regions,
      mapData: _MapData(db, MapRepository(dir: '$dir/cells', client: client)),
      recorder: _Recorder(),
      group: _Group(),
      client: client,
      online: () async => online,
      storageFull: () async => full,
      now: () => clock,
      stallLimit: stallLimit,
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    dir = tempDir().path;
    db = openDb('$dir/ski.db');
    regions = _Regions();
    clock = t0;
    online = true;
    asked = 0;
    status = 200;
    full = false;
    tiles = 'https://tiles.example/1/{z}/{x}/{y}.pbf';
  });

  Future<void> wait() => Future.delayed(const Duration(milliseconds: 50));

  /// Starts a download and waits until MapLibre has it.
  Future<({Future<void> done})> begin(KeptMapController c) async {
    final before = regions.styles.length;
    final done = c.keep(c.view.value.here!);
    while (regions.styles.length == before) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    return (done: done);
  }

  Future<void> download(KeptMapController c) async {
    final (:done) = await begin(c);
    regions.running!.add((0.5, 1000));
    await pumpEventQueue();
    expect(c.view.value.progress, 0.5);
    await regions.running!.close();
    await done;
  }

  test('takes the larger of two ski areas at the same place, within the limits', () {
    final area = offlineAreaAt(_map(), _here)!;
    expect(area.id, 'big');
    expect(area.contains(_here), isTrue);
    expect(offlineAreaAt(_map(), const GeoPoint(52, 13)), isNull);

    // As long as the longest there are.
    final long = SkiMap(
      areas: const [SkiArea(id: 'a', name: 'a', center: _here)],
      lifts: [for (var i = 0; i < 60; i++) _lift('a', _here, i)],
      pistes: const [],
    );
    final cut = offlineAreaAt(long, _here)!;
    expect(cut.contains(_here), isTrue);
    expect(offlineTileCount(cut.southWest, cut.northEast), lessThan(3000));
    expect(cut.megabytes, lessThan(50));
  });

  test('offers the ski area once, only with a connection, and asks nobody for it', () async {
    online = false;
    final c = start()..located(_here);
    await wait();
    expect(c.view.value.offer, isFalse);
    expect(c.view.value.here!.id, 'big');

    online = true;
    c.located(_here);
    await wait();
    expect(c.view.value.offer, isFalse, reason: 'looks for a connection once a minute');
    clock = clock.add(const Duration(minutes: 2));
    c.located(_here);
    await wait();
    expect(c.view.value.offer, isTrue);
    expect(asked, 0);

    c.dismissOffer();
    expect(c.view.value.offer, isFalse);
    final later = start()..located(_farAway);
    await wait();
    expect(later.view.value.offer, isFalse);
    expect(later.view.value.here!.id, 'far');
  });

  test('keeps a map, and offers again only at another ski area', () async {
    final c = start()..located(_here);
    await wait();
    await download(c);
    final v = c.view.value;
    expect((v.kept!.id, v.kept!.megabytes, v.keptAt, v.tiles), ('big', 21, t0, tiles));
    expect((v.loading, v.failed, v.offer), (null, null, false));
    expect(asked, 1);

    clock = clock.add(const Duration(days: 1));
    final next = start()..located(_here);
    await wait();
    expect(next.view.value.offer, isFalse);
    expect(next.view.value.tiles, tiles);
    clock = clock.add(const Duration(minutes: 2));
    next.located(_farAway);
    await wait();
    expect(next.view.value.offer, isTrue);
  });

  test('a new map replaces the old one only once it is complete', () async {
    final c = start()..located(_here);
    await download(c);
    final old = tiles;
    tiles = 'https://tiles.example/2/{z}/{x}/{y}.pbf';

    final (done: failing) = await begin(c);
    expect(regions.styles.last, jsonEncode(offlineStyle(tiles)));
    expect(regions.regions, {1, 2});
    regions.running!.addError('no');
    await failing;
    expect(c.view.value.failed, isNotNull);
    expect(c.view.value.tiles, old);
    expect(regions.regions, {1});

    await download(c);
    expect(c.view.value.failed, isNull);
    expect(c.view.value.tiles, tiles);
    expect(regions.regions, {3});
  });

  test('says so when nothing arrives any more, or the server is not there', () async {
    final c = start(stallLimit: const Duration(milliseconds: 100))..located(_here);
    await c.keep(c.view.value.here!);
    expect(c.view.value.failed!.id, 'big');
    expect(c.view.value.kept, isNull);
    expect(regions.regions, isEmpty);
    status = 503;
    await c.keep(c.view.value.here!);
    expect(c.view.value.failed!.id, 'big');
    expect(regions.styles, hasLength(1));
  });

  test('tells a full storage from a bad connection', () async {
    final c = start(stallLimit: const Duration(milliseconds: 100))..located(_here);
    full = true;
    await c.keep(c.view.value.here!);
    expect(c.view.value.storageFull, isTrue);
    full = false;
    await c.keep(c.view.value.here!);
    expect(c.view.value.failed, isNotNull);
    expect(c.view.value.storageFull, isFalse);
  });

  test('stops at the size the terms allow', () async {
    final c = start()..located(_here);
    final (:done) = await begin(c);
    regions.running!.add((0.9, 50000001));
    await done;
    expect(c.view.value.failed, isNotNull);
    expect(regions.regions, isEmpty);
  });

  test('can be cancelled and removed, and is not offered after that', () async {
    final c = start()..located(_here);
    final (:done) = await begin(c);
    await c.remove();
    await done;
    expect((c.view.value.loading, c.view.value.failed, c.view.value.kept), (null, null, null));
    expect(regions.regions, isEmpty);

    await download(c);
    await c.remove();
    expect((c.view.value.kept, c.view.value.tiles), (null, null));
    expect(regions.regions, isEmpty);
    clock = clock.add(const Duration(hours: 1));
    c.located(_farAway);
    await wait();
    expect(c.view.value.offer, isFalse);
  });

  test('an app closed during the download says so and does not go on by itself', () async {
    final c = start()..located(_here);
    await begin(c);
    final next = start()..located(_here);
    await wait();
    expect(next.view.value.failed!.id, 'big');
    expect(next.view.value.loading, isNull);
    expect(next.view.value.offer, isFalse);
    expect(asked, 1);
  });

  test('everything the map draws is in the download', () {
    final style = jsonDecode(buildMapStyle(dark: false, tiles: tiles)) as Map;
    final kept = offlineStyle(tiles);
    Set<String> fonts(Map style) => {
      for (final layer in style['layers'] as List)
        if ((layer as Map)['layout'] case {'text-font': final List names}) names.join(','),
    };
    expect(fonts(kept), containsAll(fonts(style)));
    expect(style['glyphs'], kept['glyphs']);
    expect((style['sources'] as Map)['land'], (kept['sources']! as Map)['land']);
    expect(mapGlyphs, startsWith('https://'));
  });
}
