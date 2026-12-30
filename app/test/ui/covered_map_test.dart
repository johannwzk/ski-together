import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/map/map_scene.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/services.dart';

/// A map that draws nothing and writes down what it is told.
class _FakeMap extends MapLibrePlatform {
  static final all = <_FakeMap>[];

  final told = <String>[];
  LatLng? target;
  bool _created = false;

  @override
  Widget buildView(
    Map<String, dynamic> creationParams,
    OnPlatformViewCreatedCallback onPlatformViewCreated,
    Set<Factory<OneSequenceGestureRecognizer>>? gestureRecognizers,
  ) {
    if (!_created) {
      _created = true;
      all.add(this);
      onPlatformViewCreated(0);
    }
    return const SizedBox.expand();
  }

  Future<bool?> _go(String how, CameraUpdate to) async {
    told.add(how);
    if (to.toJson() case ['newCameraPosition', {'target': [final double lat, final double lon]}]) {
      target = LatLng(lat, lon);
      onCameraMovePlatform(CameraPosition(target: target!, zoom: 14));
    }
    return true;
  }

  @override
  Future<bool?> moveCamera(CameraUpdate cameraUpdate) => _go('move', cameraUpdate);

  @override
  Future<bool?> animateCamera(CameraUpdate cameraUpdate, {Duration? duration}) =>
      _go('animate', cameraUpdate);

  @override
  Future<CameraPosition?> updateMapOptions(Map<String, dynamic> optionsUpdate) async => null;

  @override
  Future<void> setGeoJsonSource(String sourceId, Map<String, dynamic> geojson) async =>
      told.add('send $sourceId');

  @override
  Future<void> pauseMap() async => told.add('pause');

  @override
  Future<void> resumeMap() async => told.add('resume');

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<dynamic>.value();
}

void main() {
  const start = GeoPoint(47, 10.3);

  late SkiMapController controller;
  late DemoWorld world;

  Future<void> show(WidgetTester tester, {required GeoPoint me, bool covered = false}) async {
    await tester.pumpWidget(
      Services(
        services: world.services,
        demo: false,
        toggleDemo: () {},
        child: MaterialApp(
          home: TickerMode(
            enabled: !covered,
            child: SkiMapView(
              controller: controller,
              initialFit: const [start],
              scene: MapScene(skiMap: SkiMap.empty(), me: me),
            ),
          ),
        ),
      ),
    );
    // Icons and lines are made outside of the test's own clock.
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<_FakeMap> showLoaded(WidgetTester tester) async {
    await show(tester, me: start);
    final map = _FakeMap.all.single;
    map.onMapStyleLoadedPlatform(null);
    // The names of the pistes come last.
    for (var i = 0; i < 20 && !map.told.contains('send piste-names'); i++) {
      await show(tester, me: start);
    }
    return map;
  }

  setUp(() {
    final before = MapLibrePlatform.createInstance;
    MapLibrePlatform.createInstance = _FakeMap.new;
    addTearDown(() => MapLibrePlatform.createInstance = before);
    _FakeMap.all.clear();
    controller = SkiMapController();
    world = DemoWorld(running: false);
  });

  testWidgets('a covered map rests, and shows where everybody is when it is seen again', (
    tester,
  ) async {
    final map = await showLoaded(tester);
    expect(map.told, contains('send me'));
    final sent = [...map.told];
    expect(sent.indexOf('send me'), lessThan(sent.indexOf('send pistes')));

    map.told.clear();
    await show(tester, me: start, covered: true);
    expect(map.told, ['pause']);

    map.told.clear();
    const further = GeoPoint(47.05, 10.3);
    await show(tester, me: further, covered: true);
    controller.keepInView(further);
    await tester.pump(const Duration(seconds: 1));
    expect(map.told, isEmpty);

    await show(tester, me: further);
    expect(map.told.take(2), ['resume', 'move']);
    expect(map.told, contains('send me'));
    expect(map.target!.latitude, closeTo(47.05, .01));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a covered map that nobody moves comes back as it was', (tester) async {
    final map = await showLoaded(tester);
    await show(tester, me: start, covered: true);
    map.told.clear();
    await show(tester, me: start);
    expect(map.told, ['resume']);
    await tester.pumpWidget(const SizedBox());
  });
}
