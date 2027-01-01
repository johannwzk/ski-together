import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/clock.dart';
import 'package:skitogether/ui/demo/demo_services.dart' show DemoWorld;
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/route/route_strings.dart';
import 'package:skitogether/ui/route/route_tools.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';
import 'painted_map.dart';

const _medrig = 'w51842448';

Future<List<RouteStop>> _stops(DemoWorld world) async {
  final tools = await RouteTools.of(world.services);
  final lift = tools.map.liftById[_medrig]!;
  final plan = tools.planner.begin(RouteStart(lift.bottom, lift: lift));
  return tools.planner.add(plan, _medrig)!.toStops(startLabel: RouteS.start);
}

SharedRoute _route(List<RouteStop> stops, {DateTime? setAt}) =>
    SharedRoute(name: 'Lunch', stops: stops, byMemberId: '', setAt: setAt ?? demoNow);

void main() {
  setUpUi();

  final strip = find.textContaining('Lunch, until').hitTestable();
  final cross = find.byTooltip(RouteS.remove).hitTestable();

  for (final (name, dark, scale) in [
    ('light', false, 1.0),
    ('dark', true, 1.0),
    ('large', false, 1.3),
  ]) {
    testWidgets('an own route goes with one tap, and comes back with another, $name', (
      tester,
    ) async {
      final world = await tester.openApp(inGroup: false, dark: dark, textScale: scale);
      final routes = world.services.routes;
      final stops = await _stops(world);
      await routes.update(RouteBook(following: _route(stops)));
      await tester.settle();
      await tester.shoot('remove_1_strip_$name');
      await tester.tap(cross);
      await tester.settle();
      expect(strip, findsNothing);
      expect(routes.book.value.following, isNull);
      await tester.shoot('remove_2_gone_$name');
      await tester.tap(find.widgetWithText(SnackBarAction, S.undo));
      await tester.settle();
      expect(strip, findsOneWidget);
    });

    testWidgets('the group’s route: from my map or for everybody, $name', (tester) async {
      final world = await tester.openApp(dark: dark, textScale: scale);
      await world.services.group.setRoute('Lunch', await _stops(world), startAt: demoNow);
      await tester.settle();
      await tester.tap(cross);
      await tester.settle();
      expect(find.text(RouteS.removeForAll), findsOneWidget);
      await tester.shoot('remove_3_group_$name');
      await tester.tapText(RouteS.removeMine);
      expect(strip, findsNothing);
      expect(world.group.view.value.group!.route, isNotNull);

      await tester.pullUpPanel();
      await tester.scrollTo(RouteS.showGroups);
      await tester.shoot('remove_4_hidden_$name');
      await tester.tapText(RouteS.showGroups);
      expect(find.text(RouteS.showGroups), findsNothing);
      expect(find.byTooltip(RouteS.remove), findsOneWidget);
    });
  }

  final evening = DateTime(demoNow.year, demoNow.month, demoNow.day, 20);
  Future<void> nextMorning(WidgetTester tester) async {
    uiNow = () => evening.add(const Duration(hours: 12));
    await tester.pump(const Duration(seconds: 21));
    await tester.settle();
  }

  testWidgets('an own route is gone the next morning, unless it was made in the evening', (
    tester,
  ) async {
    final world = await tester.openApp(inGroup: false);
    final routes = world.services.routes;
    final stops = await _stops(world);
    await routes.update(RouteBook(following: _route(stops)));
    await tester.settle();
    expect(cross, findsOneWidget);
    await nextMorning(tester);
    expect(cross, findsNothing);

    await routes.update(RouteBook(following: _route(stops, setAt: evening)));
    await tester.settle();
    expect(cross, findsOneWidget);
  });

  testWidgets('so is the group’s route', (tester) async {
    final world = await tester.openApp();
    final stops = await _stops(world);
    await world.services.group.setRoute('Lunch', stops);
    await tester.settle();
    expect(cross, findsOneWidget);
    await nextMorning(tester);
    expect(cross, findsNothing);

    world.elapsed += evening.difference(world.now).inSeconds;
    await world.services.group.setRoute('Lunch', stops);
    await tester.settle();
    expect(cross, findsOneWidget);
  });

  testWidgets('a long press on the line or the strip asks first', (tester) async {
    final world = await tester.openApp(inGroup: false);
    final stops = await _stops(world);
    await world.services.routes.update(RouteBook(following: _route(stops)));
    await tester.settle();
    final line = world.services.mapData.view.value.map.liftById[_medrig]!.line;
    final middle = GeoPoint(
      (line.first.lat + line.last.lat) / 2,
      (line.first.lon + line.last.lon) / 2,
    );
    final map = tester.state<PaintedMapState>(find.byType(PaintedMap))..moveTo(middle, 15);
    await tester.settle();
    // Beside it, as gloves do.
    await tester.longPressAt(
      tester.getTopLeft(find.byType(PaintedMap)) + map.whereIs(middle) + const Offset(24, 0),
    );
    await tester.settle();
    expect(find.text(RouteS.remove), findsOneWidget);
    await tester.closeSheet();
    expect(world.services.routes.book.value.following, isNotNull);

    await tester.longPress(strip);
    await tester.settle();
    await tester.tapText(RouteS.remove);
    expect(world.services.routes.book.value.following, isNull);
  });

  testWidgets('ski routes leave the map with one switch', (tester) async {
    final world = await tester.openApp(inGroup: false);
    Iterable<Piste> skiRoutes() => tester
        .widget<SkiMapView>(find.byType(SkiMapView))
        .scene
        .skiMap
        .pistes
        .where((p) => p.skiedAs == Difficulty.freeride);
    expect(skiRoutes(), isNotEmpty);
    await tester.tap(find.byTooltip(S.layers));
    await tester.settle();
    await tester.shoot('layers');
    await tester.tapText(S.showSkiRoutes);
    expect(skiRoutes(), isEmpty);
    expect(world.settings.settings.value.showSkiRoutes, isFalse);
  });

  test('a hidden route stays hidden after a restart, and only that one', () {
    final book = RouteBook(following: _route(const [])).hide(_route(const []));
    final again = RouteBook.fromJson(book.toJson());
    expect((again.hidden, again.following), (demoNow, null));
    expect(again.showAll().hidden, isNull);
  });

  test('an own route for the afternoon stays when the group’s is over', () {
    final later = SharedRoute(
      name: 'Afternoon',
      stops: const [],
      byMemberId: '',
      setAt: demoNow.subtract(const Duration(hours: 1)),
      startAt: demoNow.add(const Duration(hours: 3)),
    );
    expect(RouteBook(following: later).hide(_route(const [])).following, later);
  });
}
