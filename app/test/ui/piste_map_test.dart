import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/map/crowds.dart';
import 'package:skitogether/ui/map/map_hit.dart';
import 'package:skitogether/ui/map/map_scene.dart';
import 'package:skitogether/ui/pistemap/picture_scene.dart';
import 'package:skitogether/ui/pistemap/piste_map_sheet.dart';
import 'package:skitogether/ui/pistemap/piste_map_surface.dart';
import 'package:skitogether/ui/route/route_strings.dart';
import 'package:skitogether/ui/route/route_tools.dart';
import 'package:skitogether/ui/recording/record_controls.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/lift_sheet.dart';
import 'package:skitogether/ui/together/piste_sheet.dart';
import 'package:skitogether/ui/together/quick_stats.dart';

import 'harness.dart';
import 'painted_map.dart';
import 'painted_panorama.dart';

void main() {
  setUpUi();

  final surface = find.byType(PisteMapSurface);
  PisteMapSurfaceState state(WidgetTester tester) => tester.state(surface);
  Offset whereIs(WidgetTester tester, GeoPoint at) =>
      tester.getTopLeft(surface) + state(tester).whereIs(painted(at));
  final lift = demoSkiMap.lifts.firstWhere((l) => l.name == 'Versingbahn');
  final onLift = lift.line[lift.line.length ~/ 2];

  Future<FakePisteMaps> open(
    WidgetTester tester, {
    FakePisteMaps? maps,
    bool loaded = true,
    bool dark = false,
    double textScale = 1,
  }) async {
    final fake = maps ?? FakePisteMaps();
    if (loaded) fake.ready();
    await tester.openApp(dark: dark, textScale: textScale, prepare: (w) => w.pisteMaps = fake);
    await tester.tap(find.byTooltip(S.pisteMap));
    await tester.settle();
    return fake;
  }

  test('the invented panorama can be written to a file like any other', () {
    final map = paintedPanorama();
    final read = Panorama.fromJson((jsonDecode(jsonEncode(map)) as Map).cast());
    expect(read.lines, hasLength(map.lines.length));
  });

  testWidgets('without a piste map there is no button for one', (tester) async {
    await tester.openApp();
    expect(find.byTooltip(S.pisteMap), findsNothing);
    expect(find.byTooltip(S.layers), findsOneWidget);
  });

  testWidgets('piste maps are looked for before the map has moved', (tester) async {
    final fake = FakePisteMaps();
    final world = await tester.openApp(prepare: (w) => w.pisteMaps = fake);
    expect(fake.looked.first, world.services.recorder.live.value.last!.geo);
  });

  testWidgets('one tap asks, one loads it, then it is there', (tester) async {
    final maps = await open(tester, loaded: false);
    expect(find.text(S.pisteMapText('testberg.example', 15)), findsOneWidget);
    expect(find.textContaining('Bergbahnen Testberg'), findsOneWidget);
    await tester.shoot('piste_map_offer');
    await tester.tapText(S.pisteMapLoad);
    expect(maps.calls, ['load']);
    maps.progress(0.4);
    await tester.settle();
    expect(find.text(S.pisteMapLoading), findsOneWidget);
    await tester.shoot('piste_map_loading');
    maps.progress(0.4, preparing: true);
    await tester.settle();
    expect(find.text(S.pisteMapPreparing), findsOneWidget);
    maps.ready();
    await tester.settle();
    expect(find.byType(PisteMapSheet), findsNothing);
    expect(surface, findsOneWidget);
  });

  testWidgets('it can be stopped, and a failure says what to do', (tester) async {
    final maps = await open(tester, loaded: false);
    await tester.tapText(S.pisteMapLoad);
    await tester.tapText(S.cancel);
    expect(maps.calls, ['load', 'cancel']);
    maps.fail(PisteMapProblem.offline);
    await tester.settle();
    expect(find.text(S.offlineFailedText), findsOneWidget);
    maps.fail(PisteMapProblem.moved);
    await tester.settle();
    expect(find.text(S.pisteMapPage), findsOneWidget);
    await tester.tapText(S.tryAgain);
    expect(maps.calls.last, 'load');
  });

  for (final (problem, text) in [
    (PisteMapProblem.unreadable, () => S.pisteMapUnreadable),
    (PisteMapProblem.storageFull, () => S.offlineFullText),
  ]) {
    testWidgets('with ${problem.name} it says so and the normal map stays', (tester) async {
      final maps = await open(tester, loaded: false);
      await tester.tapText(S.pisteMapLoad);
      maps.progress(0.6, preparing: true);
      await tester.settle();
      maps.fail(problem);
      await tester.settle();
      expect(find.text(text()), findsOneWidget);
      expect(find.text(S.tryAgain), findsOneWidget);
      await tester.shoot('piste_map_${problem.name}');
      await tester.closeSheet();
      expect(surface, findsNothing);
      expect(find.byTooltip(S.layers), findsOneWidget);
      expect(find.byTooltip(S.pisteMap), findsOneWidget);
    });
  }

  testWidgets('it goes on behind a closed sheet and takes the map from nobody', (tester) async {
    final maps = await open(tester, loaded: false);
    await tester.tapText(S.pisteMapLoad);
    await tester.closeSheet();
    maps.ready();
    await tester.settle();
    expect(surface, findsNothing);
    await tester.tap(find.byTooltip(S.pisteMap));
    await tester.settle();
    expect(surface, findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('everybody is on it, dark: $dark', (tester) async {
      await open(tester, dark: dark);
      final scene = state(tester).widget.scene;
      expect(scene.me, isNotNull);
      expect(state(tester).markers.single, isNotEmpty);
      expect(find.textContaining('Bergbahnen Testberg'), findsOneWidget);
      // I am where I can be seen.
      final me = state(tester).whereIs(scene.me!.at);
      expect(me.dx, inInclusiveRange(40, 310));
      expect(me.dy, inInclusiveRange(110, 600));
      await tester.shoot('piste_map${dark ? '_dark' : ''}');
      await tester.tap(find.byTooltip(S.fitAll));
      await tester.settle();
      await tester.shoot('piste_map_all${dark ? '_dark' : ''}');
    });
  }

  testWidgets('the same button leads back', (tester) async {
    await open(tester);
    expect(find.byTooltip(S.layers), findsNothing);
    await tester.tap(find.byTooltip(S.normalMap));
    await tester.settle();
    expect(surface, findsNothing);
    expect(find.byTooltip(S.layers), findsOneWidget);
  });

  testWidgets('a tap on a lift or a piste opens the same as on the normal map', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip(S.fitAll));
    await tester.settle();
    await tester.tapAt(whereIs(tester, onLift));
    await tester.settle();
    expect(find.byType(LiftSheet), findsOneWidget);
    expect(state(tester).widget.scene.courses.first.parts, isNotEmpty);
    await tester.shoot('piste_map_lift');
    await tester.closeSheet();
    expect(find.byType(PisteSheet), findsNothing);
  });

  testWidgets('two taps zoom in, and a finger moves the picture', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip(S.fitAll));
    await tester.settle();
    final before = whereIs(tester, lift.top) - whereIs(tester, lift.bottom);
    const spot = Offset(190, 330);
    await tester.tapAt(spot);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(spot);
    await tester.settle();
    final after = whereIs(tester, lift.top) - whereIs(tester, lift.bottom);
    expect(after.distance, closeTo(before.distance * 2, 2));
    expect(find.byType(BottomSheet), findsNothing);

    final was = whereIs(tester, lift.top);
    await tester.dragFrom(spot, const Offset(-60, -40));
    await tester.settle();
    expect(whereIs(tester, lift.top).dx, lessThan(was.dx - 30));
  });

  testWidgets('what is not found on the picture opens on the normal map', (tester) async {
    await open(
      tester,
      maps: FakePisteMaps(here: paintedPanorama(without: {lift.id})),
    );
    await tester.tap(find.byTooltip(S.search));
    await tester.settle();
    await tester.enterText(find.byType(TextField), 'versingbahn');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.settle();
    expect(find.byType(LiftSheet), findsOneWidget);
    expect(surface, findsNothing);
  });

  testWidgets('a hut that was looked for gets a ring', (tester) async {
    await open(tester);
    final hut = demoSkiMap.places.firstWhere((p) => p.name == 'Panoramarestaurant Medrigalm').point;
    await tester.tap(find.byTooltip(S.search));
    await tester.settle();
    await tester.enterText(find.byType(TextField), 'medrigalm');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.settle();
    expect(surface, findsOneWidget);
    final scene = state(tester).widget.scene;
    expect(scene.marked!.at.distanceTo(painted(hut)), lessThan(0.03));
    expect(scene.courses, isEmpty);
    await tester.shoot('piste_map_hut');
  });

  testWidgets('the route I follow runs along the painted lifts and pistes', (tester) async {
    final fake = FakePisteMaps()..ready();
    final world = await tester.openApp(prepare: (w) => w.pisteMaps = fake);
    final tools = await RouteTools.of(world.services);
    var plan = tools.planner.begin(RouteStart(lift.bottom, lift: tools.map.liftById[lift.id]!));
    for (final id in [lift.id, 'w378888575']) {
      plan = tools.planner.add(plan, id) ?? plan;
    }
    await world.services.group.setRoute(
      'Mittag',
      plan.toStops(startLabel: 'Start'),
      startAt: demoNow,
    );
    await tester.settle();
    await tester.tap(find.byTooltip(S.pisteMap));
    await tester.settle();
    final routes = state(tester).widget.scene.courses.where((c) => c.track != null);
    expect(routes, isNotEmpty);
    for (final c in routes) {
      expect(c.parts, hasLength(1), reason: 'no gaps');
    }
    await tester.tap(find.byTooltip(S.fitAll));
    await tester.settle();
    await tester.shoot('piste_map_route');
  });

  testWidgets('a tap on a piste leads to that very point, along the painted pistes', (
    tester,
  ) async {
    final fake = FakePisteMaps()..ready();
    final world = await tester.openApp(prepare: (w) => w.pisteMaps = fake);
    await tester.tap(find.byTooltip(S.pisteMap));
    await tester.settle();
    final piste = demoSkiMap.pisteById['w378888575']!;
    MapHit? touch(GeoPoint p) => state(tester).hitAt(state(tester).whereIs(painted(p)));
    // Other pistes, and people, are near some of its points.
    final middle = piste.line.firstWhere((p) => touch(p)?.piste == piste);
    final hit = touch(middle)!;
    expect(distanceM(hit.at!, middle), lessThan(30));
    state(tester).widget.onTap!(hit);
    await tester.settle();
    expect(state(tester).widget.scene.spots, hasLength(1));
    await tester.shoot('piste_map_piste');
    await tester.tapText(RouteS.here);
    final end = world.services.routes.book.value.following!.stops.last;
    expect(end.featureId, piste.id);
    expect(distanceM(end.geo, middle), lessThan(40));
    final scene = state(tester).widget.scene;
    expect(scene.courses.where((c) => c.track != null && c.parts.isNotEmpty), isNotEmpty);
    expect(scene.spots.single.at.distanceTo(painted(middle)), lessThan(0.01));
    await tester.shoot('piste_map_route_here');
  });

  testWidgets('junctions are dots to tap where the painted pistes meet too', (tester) async {
    await open(tester);
    final all = state(tester).widget.scene.scene.junctions;
    final shown = state(tester).widget.scene.junctions;
    expect(shown, isNotEmpty);
    for (final (junction, at) in shown) {
      expect(at.distanceTo(painted(junction.at)), lessThan(0.01));
    }
    final (junction, at) = shown.firstWhere(
      (j) => state(tester).hitAt(state(tester).whereIs(j.$2))?.junction == j.$1,
    );
    state(tester).widget.onTap!(state(tester).hitAt(state(tester).whereIs(at)));
    await tester.settle();
    expect(find.text(S.junction(junction.label)), findsOneWidget);
    expect(find.text(RouteS.here), findsOneWidget);
    await tester.shoot('piste_map_junction');

    // One whose pistes are not on the picture has no certain place there.
    final gone = {for (final p in junction.pistes) p.id};
    final maker = PictureSceneMaker(PanoramaPlacer(paintedPanorama(without: gone), demoSkiMap));
    final scene = maker.make(MapScene(skiMap: demoSkiMap, junctions: all));
    expect(scene.junctions.map((j) => j.$1), isNot(contains(junction)));
  });

  testWidgets('a hut is a sign to tap', (tester) async {
    await open(tester);
    final (hut, at) = state(tester).widget.scene.huts
        .firstWhere((h) => state(tester).hitAt(state(tester).whereIs(h.$2))?.place == h.$1);
    expect(at.distanceTo(painted(hut.point)), lessThan(0.015));
    await tester.shoot('piste_map_huts');
    state(tester).widget.onTap!(state(tester).hitAt(state(tester).whereIs(at)));
    await tester.settle();
    expect(find.text(hut.name!), findsWidgets);
    expect(find.text(RouteS.here), findsOneWidget);
  });

  testWidgets('two fingers zoom and never turn the page', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip(S.fitAll));
    await tester.settle();
    final page = tester.getTopLeft(surface);
    double wide() => (whereIs(tester, lift.top) - whereIs(tester, lift.bottom)).distance;
    for (final (from, to) in [
      // Both on the picture, and one of them on the panel.
      (const Offset(150, 330), const Offset(260, 330)),
      (
        Offset(200, tester.getCenter(find.byType(BigButton).hitTestable().first).dy),
        const Offset(260, 330),
      ),
    ]) {
      final before = wide();
      final one = await tester.startGesture(from, pointer: 7);
      final two = await tester.startGesture(to, pointer: 8);
      await tester.pump();
      for (var i = 0; i < 10; i++) {
        await one.moveBy(const Offset(-12, 0));
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.getTopLeft(surface), page);
      }
      await one.up();
      await two.up();
      await tester.settle();
      expect(tester.getTopLeft(surface), page);
      if (from.dy == 330) expect(wide(), greaterThan(before * 1.3));
    }
  });

  testWidgets('a place of my own is saved with a long press and stays there', (tester) async {
    final fake = FakePisteMaps()..ready();
    final world = await tester.openApp(prepare: (w) => w.pisteMaps = fake);
    await tester.tap(find.byTooltip(S.pisteMap));
    await tester.settle();
    await tester.tap(find.byTooltip(S.fitAll));
    await tester.settle();
    await tester.longPressAt(whereIs(tester, onLift));
    await tester.settle();
    await tester.tapText(RouteS.savePlace);
    await tester.enterText(find.byType(TextField), 'Sunny bench');
    await tester.tapText(RouteS.save);
    final own = world.services.routes.book.value.places.single;
    final (shown, at) = state(tester).widget.scene.ownPlaces.single;
    expect(shown, own);
    expect(at.at.distanceTo(painted(onLift)), lessThan(0.02));
    expect(state(tester).hitAt(state(tester).whereIs(at.at))?.own, own);
    await tester.shoot('piste_map_own');
  });

  testWidgets('a new picture is shown without anything on it', (tester) async {
    await open(tester, maps: FakePisteMaps(unprepared: true));
    expect(surface, findsOneWidget);
    expect(find.text(S.pisteMapNew), findsOneWidget);
    final scene = state(tester).widget.scene;
    expect(scene.me, isNull);
    expect(state(tester).markers, const Markers());
    await tester.shoot('piste_map_new');
    await tester.tap(find.textContaining('Bergbahnen Testberg'));
    await tester.settle();
    expect(find.text(S.pisteMapNew), findsNWidgets(2));
    expect(find.text(S.pisteMapRough), findsNothing);
  });

  const farAway = GeoPoint(47.5, 11.1);
  for (final (name, unprepared, at, message) in [
    ('that is new', true, null, () => S.pisteMapNew),
    ('of another place', false, farAway, () => S.pisteMapNotHere),
  ]) {
    testWidgets('on a piste map $name, my position leads to the normal map', (tester) async {
      final fake = FakePisteMaps(unprepared: unprepared)..ready();
      final world = await tester.openApp(prepare: (w) => w.pisteMaps = fake);
      final live = world.recorder.live;
      await tester.tap(find.byTooltip(S.pisteMap));
      await tester.settle();
      if (at != null) {
        final last = live.value.last!;
        live.value = LiveSnapshot(
          status: live.value.status,
          last: TrackPoint(time: last.time, lat: at.lat, lon: at.lon),
        );
      }
      final me = live.value.last!.geo;
      await tester.tap(find.byTooltip(S.locateMe));
      await tester.settle();
      expect(surface, findsNothing);
      expect(find.text(message()), findsOneWidget);
      final map = find.byType(PaintedMap);
      final mine = tester.state<PaintedMapState>(map).whereIs(me);
      expect((Offset.zero & tester.getSize(map)).contains(mine), isTrue);
      await tester.shoot('piste_map_to_me_${unprepared ? 'new' : 'elsewhere'}');
    });
  }

  for (final textScale in [1.0, 1.3]) {
    testWidgets('its note pushes no button under the header, text $textScale', (tester) async {
      await open(tester, maps: FakePisteMaps(unprepared: true), textScale: textScale);
      expect(find.text(S.pisteMapNew), findsOneWidget);
      final header = tester.getRect(find.byType(QuickStats)).bottom;
      for (final label in [S.normalMap, S.locateMe]) {
        expect(tester.getRect(find.byTooltip(label)).top, greaterThanOrEqualTo(header));
      }
      final credits = tester.getRect(find.textContaining('Bergbahnen Testberg'));
      await tester.shoot('piste_map_note_${(textScale * 10).round()}');
      expect(credits.overlaps(tester.getRect(find.byTooltip(S.locateMe))), isFalse);
    });
  }

  for (final (size, textScale) in [
    (phone, 1.0),
    (phone, 1.3),
    (smallPhone, 1.0),
    (smallPhone, 1.3),
  ]) {
    testWidgets('no connection is said beside five buttons, $size, text $textScale', (
      tester,
    ) async {
      final world = await tester.openApp(
        size: size,
        textScale: textScale,
        prepare: (w) => w.pisteMaps = FakePisteMaps()..ready(),
      );
      final view = world.services.mapData.view as ValueNotifier<MapDataView>;
      view.value = MapDataView(status: MapDataStatus.offline, map: demoSkiMap);
      await tester.settle();
      final header = tester.getRect(find.byType(QuickStats)).bottom;
      final help = tester.getRect(find.byTooltip(S.helpTitle));
      expect(help.top, greaterThanOrEqualTo(header));
      for (final label in [S.search, S.layers, S.pisteMap, S.fitAll, S.locateMe]) {
        final button = tester.getRect(find.byTooltip(label));
        expect(button.top, greaterThanOrEqualTo(header));
        expect(button.overlaps(help), isFalse, reason: label);
      }
      final note = tester.getRect(find.text(S.mapOffline));
      expect(note.top, greaterThanOrEqualTo(header));
      expect(note.overlaps(help), isFalse);
      await tester.shoot('no_connection_${size.width.round()}_${(textScale * 10).round()}');
    });
  }

  testWidgets('elsewhere the normal map comes back, and it can be removed', (tester) async {
    final maps = await open(tester);
    await tester.tap(find.textContaining('Bergbahnen Testberg'));
    await tester.settle();
    expect(find.text(S.pisteMapRough), findsOneWidget);
    await tester.shoot('piste_map_about');
    await tester.tapText(S.remove);
    expect(maps.calls, ['remove']);
    expect(surface, findsNothing);
    expect(find.byTooltip(S.pisteMap), findsOneWidget);
    maps.leave();
    await tester.settle();
    expect(find.byTooltip(S.pisteMap), findsNothing);
  });

  testWidgets('holding where nothing is known says what to hold', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip(S.fitAll));
    await tester.settle();
    // Above the panel and between the buttons.
    final nothing = [
      for (var y = 130.0; y < 320; y += 10)
        for (var x = 80.0; x < 220; x += 10) Offset(x, y),
    ].firstWhere((o) => state(tester).hitAt(o) == null);
    await tester.longPressAt(tester.getTopLeft(surface) + nothing);
    await tester.settle();
    expect(find.text(S.pisteMapHold), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.settle();
    await tester.longPressAt(whereIs(tester, onLift));
    await tester.settle();
    expect(find.byType(BottomSheet), findsOneWidget);
  });

  testWidgets('a map that is left as it is asks again for what is missing', (tester) async {
    final fake = FakePisteMaps();
    await tester.openApp(prepare: (w) => w.pisteMaps = fake);
    final before = fake.looked.length;
    await tester.pump(const Duration(seconds: 16));
    expect(fake.looked.length, greaterThan(before));
    expect(fake.looked.last, fake.looked[before - 1]);
  });
}
