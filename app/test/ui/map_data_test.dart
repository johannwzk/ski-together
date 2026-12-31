import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/route/route_strings.dart';
import 'package:skitogether/ui/route/route_tools.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

/// Remembers which places the lifts and pistes were asked for.
class _MapData extends DemoMapData {
  final asked = <GeoPoint>[];

  @override
  Future<void> ensureAround(GeoPoint center) async => asked.add(center);
}

void main() {
  setUpUi();

  testWidgets('after a look at another day the map has its own lifts again', (tester) async {
    final data = _MapData();
    await tester.openApp(prepare: (w) => w.mapData = data);
    final here = data.asked.last;
    await tester.tapText(S.tabHistory);
    data.asked.clear();
    await tester.tapText('See');
    expect(data.asked, isNotEmpty);
    expect(data.asked, isNot(contains(here)));

    data.asked.clear();
    await tester.pump(const Duration(minutes: 1));
    expect(data.asked, isEmpty, reason: 'the day is still being looked at');
    await tester.binding.handlePopRoute();
    await tester.settle();
    await tester.tapText(S.tabTogether);
    expect(data.asked, isNotEmpty);
    expect(data.asked.toSet(), {here});
  });

  testWidgets('without reception a map that is left as it is asks again', (tester) async {
    final data = _MapData();
    await tester.openApp(prepare: (w) => w.mapData = data);
    final here = data.asked.last;
    data.asked.clear();
    await tester.pump(const Duration(seconds: 16));
    expect(data.asked, [here]);
  });

  testWidgets('a route is found although the map shows another place by then', (tester) async {
    final data = _MapData();
    final world = await tester.openApp(prepare: (w) => w.mapData = data);
    final tools = await RouteTools.of(world.services);
    final lift = tools.map.lifts.firstWhere((l) => l.name == 'Medrigjochbahn');
    final plan = tools.planner.add(
      tools.planner.begin(RouteStart(lift.bottom, lift: lift)),
      lift.id,
    )!;
    final elsewhere = MapDataView(
      status: MapDataStatus.ready,
      map: SkiMap(
        areas: const [],
        lifts: const [
          Lift(id: 'x', type: LiftType.gondola, line: [GeoPoint(46, 8), GeoPoint(46.01, 8)]),
        ],
        pistes: const [],
      ),
    );
    // As on a phone, where the search takes a moment.
    RouteTools.inBackground = true;
    addTearDown(() => RouteTools.inBackground = false);
    world.settings.settings.value = world.settings.settings.value.copyWith(
      maxDifficulty: Difficulty.easy,
    );
    await tester.runAsync(() async {
      await world.services.group.setRoute(
        'Lunch',
        plan.toStops(startLabel: RouteS.start),
        startAt: demoNow,
      );
      final searching = RouteTools.of(world.services);
      (data.view as ValueNotifier<MapDataView>).value = elsewhere;
      await searching;
      await RouteTools.of(world.services);
    });
    await tester.settle();
    expect(find.textContaining('Lunch, until').hitTestable(), findsOneWidget);
  });
}
