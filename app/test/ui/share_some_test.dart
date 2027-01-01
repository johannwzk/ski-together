import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/demo/demo_services.dart' show DemoWorld;
import 'package:skitogether/ui/route/route_strings.dart';
import 'package:skitogether/ui/route/route_tools.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

const _medrig = 'w51842448';

Future<List<RouteStop>> _stops(DemoWorld world) async {
  final tools = await RouteTools.of(world.services);
  final lift = tools.map.liftById[_medrig]!;
  final plan = tools.planner.begin(RouteStart(lift.bottom, lift: lift));
  return tools.planner.add(plan, _medrig)!.toStops(startLabel: RouteS.start);
}

extension on WidgetTester {
  /// Plans a route and opens the sheet that shares it.
  Future<void> plan(DemoWorld world) async {
    final stops = await _stops(world);
    await world.services.routes.update(
      RouteBook(
        following: SharedRoute(name: 'Lunch', stops: stops, byMemberId: '', setAt: demoNow),
      ),
    );
    await settle();
    await openRoute();
    await tapText(RouteS.share);
  }

  Future<void> openRoute() async {
    await tap(find.textContaining('Lunch, until').hitTestable());
    await settle();
  }

  Future<void> tapChip(String name) async {
    await tap(chip(name).hitTestable());
    await settle();
  }

  bool isChosen(String name) => widget<FilterChip>(chip(name)).selected;
}

Finder chip(String name) => find.widgetWithText(FilterChip, name);
Finder button(String text) => find.widgetWithText(FilledButton, text);

void main() {
  setUpUi();

  for (final (name, dark, scale) in [
    ('light', false, 1.0),
    ('dark', true, 1.0),
    ('large', false, 1.3),
  ]) {
    testWidgets('a route for some of the group, $name', (tester) async {
      final world = await tester.openApp(dark: dark, textScale: scale);
      // I am where Lena is, and Jonas is a few chairs behind.
      final lena = world.group.view.value.others.firstWhere((m) => m.id == 'lena').position!;
      (world.services.recorder.live as ValueNotifier<LiveSnapshot>).value = LiveSnapshot(
        status: RecorderStatus.recording,
        last: TrackPoint(time: demoNow, lat: lena.lat, lon: lena.lon),
        activity: lena.activity!,
      );
      await tester.plan(world);
      for (final m in [S.you, 'Lena', 'Jonas', 'Nora', 'Mia']) {
        expect(tester.isChosen(m), isTrue, reason: m);
      }
      await tester.shoot('some_1_all_$name');

      await tester.tapText(RouteS.onlyNear);
      expect(
        [
          for (final m in [S.you, 'Lena', 'Jonas', 'Nora', 'Tobi', 'Mia']) tester.isChosen(m),
        ],
        [true, true, true, false, false, false],
      );
      expect(button('Share with Lena and Jonas'), findsOneWidget);
      await tester.shoot('some_2_near_$name');
      await tester.tapText(RouteS.everybody);
      expect(find.text(RouteS.everybody), findsNothing);

      for (final m in ['Lena', 'Nora', 'Mia', 'Tobi']) {
        if (chip(m).evaluate().isNotEmpty) await tester.tapChip(m);
      }
      await tester.shoot('some_3_one_$name');
      await tester.ensureVisible(button('Share with Jonas'));
      await tester.settle();
      await tester.tap(button('Share with Jonas'));
      await tester.settle();
      expect(world.group.lastShared!.people, {'me', 'jonas'});
      // On the page, and for a moment at the bottom.
      expect(find.text('Shared with Jonas.'), findsNWidgets(2));
      await tester.shoot('some_4_shared_$name');

      // It says so later too, and where it can be ended.
      await tester.closeSheet();
      await tester.pump(const Duration(seconds: 9));
      await tester.settle();
      await tester.tap(find.byTooltip(RouteS.remove).hitTestable());
      await tester.settle();
      expect(find.text('Shared with Jonas.'), findsOneWidget);
      await tester.shoot('some_5_end_$name');
    });
  }

  testWidgets('everybody costs no extra tap and names nobody', (tester) async {
    final world = await tester.openApp();
    await tester.plan(world);
    await tester.tap(button(RouteS.share).hitTestable().last);
    await tester.settle();
    expect(world.group.lastShared!.people, isNull);
    expect(find.text(RouteS.shared), findsOneWidget);
  });

  testWidgets('the next one goes to the same people', (tester) async {
    final world = await tester.openApp();
    final stops = await _stops(world);
    await world.services.group.setRoute('Before', stops, people: {'me', 'lena'});
    world.group.lastShared = null;
    await tester.plan(world);
    expect((tester.isChosen('Lena'), tester.isChosen('Jonas')), (true, false));
    await tester.tap(button('Share with Lena'));
    await tester.settle();
    expect(world.group.lastShared!.people, {'me', 'lena'});
  });

  testWidgets('with nobody left there is nothing to share', (tester) async {
    final world = await tester.openApp();
    final stops = await _stops(world);
    await world.services.group.setRoute('Before', stops, people: {'me', 'lena'});
    await tester.plan(world);
    await tester.tapChip('Lena');
    expect(tester.widget<FilledButton>(button(RouteS.share).last).onPressed, isNull);
  });

  testWidgets('once those who had it have left it is for who is still there', (tester) async {
    final world = await tester.openApp();
    final stops = await _stops(world);
    await world.services.group.setRoute('Before', stops, people: {'me', 'lena'});
    final others = world.services.group.view.value.others.map((m) => m.id).toList();
    for (final id in others.where((id) => id != 'jonas')) {
      await world.services.group.removeMember(id);
    }
    world.group.lastShared = null;
    await tester.plan(world);
    expect(find.byType(FilterChip), findsNothing);
    await tester.tap(button(RouteS.share).hitTestable().last);
    await tester.settle();
    expect(world.group.lastShared!.people, isNull);
  });

  testWidgets('a server up to 0.4.1 has only one for everybody', (tester) async {
    final world = await tester.openApp(prepare: (w) => w.group.routesForSome = false);
    await tester.plan(world);
    expect(find.byType(FilterChip), findsNothing);
    expect(button(RouteS.share), findsWidgets);
  });
}
