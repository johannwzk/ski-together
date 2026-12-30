import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/pistemap/piste_map_sheet.dart';
import 'package:skitogether/ui/pistemap/piste_map_surface.dart';
import 'package:skitogether/ui/route/route_tools.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/lift_sheet.dart';
import 'package:skitogether/ui/together/piste_sheet.dart';

import 'harness.dart';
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
  }) async {
    final fake = maps ?? FakePisteMaps();
    if (loaded) fake.ready();
    await tester.openApp(dark: dark, prepare: (w) => w.pisteMaps = fake);
    await tester.tap(find.byTooltip(S.pisteMap));
    await tester.settle();
    return fake;
  }

  testWidgets('without a piste map there is no button for one', (tester) async {
    await tester.openApp();
    expect(find.byTooltip(S.pisteMap), findsNothing);
    expect(find.byTooltip(S.layers), findsOneWidget);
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
      expect(scene.people, isNotEmpty);
      expect(scene.misses, isFalse);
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

  testWidgets('a new picture is shown without anything on it', (tester) async {
    await open(tester, maps: FakePisteMaps(unprepared: true));
    expect(surface, findsOneWidget);
    expect(find.text(S.pisteMapNew), findsOneWidget);
    final scene = state(tester).widget.scene;
    expect(scene.me, isNull);
    expect(scene.people, isEmpty);
    await tester.tap(find.byTooltip(S.locateMe));
    await tester.settle();
    expect(find.text(S.pisteMapNew), findsNWidgets(2));
    await tester.shoot('piste_map_new');
  });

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
    await tester.longPressAt(tester.getTopLeft(surface) + const Offset(110, 300));
    await tester.settle();
    expect(find.text(S.pisteMapHold), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.settle();
    await tester.longPressAt(whereIs(tester, onLift));
    await tester.settle();
    expect(find.byType(BottomSheet), findsOneWidget);
  });
}
