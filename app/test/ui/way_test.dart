import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/route/route_strings.dart';
import 'package:skitogether/ui/route/way_page.dart';
import 'package:skitogether/ui/route/way_view.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';
import 'painted_map.dart';

void main() {
  setUpUi();

  Future<void> routeTo(WidgetTester tester, String query) async {
    await tester.tap(find.byTooltip(S.search));
    await tester.settle();
    await tester.enterText(find.byType(TextField), query);
    await tester.settle();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.settle();
    await tester.tapText(RouteS.here);
    await tester.settle();
  }

  PaintedMapState map(WidgetTester tester) => tester.state<PaintedMapState>(
    find.descendant(of: find.byType(WayPage), matching: find.byType(PaintedMap)),
  );

  for (final (name, dark, scale) in [
    ('light', false, 1.0),
    ('dark', true, 1.0),
    ('large', false, 1.3),
  ]) {
    testWidgets('to a hut, $name', (tester) async {
      await tester.openApp(dark: dark, textScale: scale);
      await routeTo(tester, 'Versingalpe');
      final hut = demoSkiMap.places.firstWhere((p) => p.name == 'Versingalpe').point;
      final scene = map(tester).widget.view.scene;
      expect(scene.meet, hut);
      expect(distanceM(scene.track.single.points.last, hut), lessThan(60));
      expect(find.byType(WayLegs), findsOneWidget);
      await tester.shoot('way-hut-$name');
    });

    testWidgets('to a lift and a piste, $name', (tester) async {
      await tester.openApp(dark: dark, textScale: scale);
      await routeTo(tester, 'Versingbahn');
      final lift = demoSkiMap.lifts.firstWhere((l) => l.name == 'Versingbahn');
      expect(map(tester).widget.view.scene.meet, lift.bottom);
      await tester.shoot('way-lift-$name');
      await tester.pageBack();
      await tester.settle();
      expect(find.text(RouteS.here), findsOneWidget);
      await tester.closeSheet();
      await routeTo(tester, '31');
      expect(find.byType(WayPage), findsOneWidget);
      await tester.shoot('way-piste-$name');
    });
  }

  testWidgets('the first way asks what one likes to ski, but not while recording', (tester) async {
    void neverAsked(DemoWorld world) =>
        world.settings.settings.value = world.settings.settings.value.copyWith(pisteAsked: false);
    await tester.openApp(prepare: neverAsked);
    await routeTo(tester, 'Versingalpe');
    expect(find.byType(WayPage), findsOneWidget);
    expect(find.text(S.askHardest), findsNothing);

    await tester.openApp(recording: false, prepare: neverAsked);
    await routeTo(tester, 'Versingalpe');
    expect(find.text(S.askHardest), findsOneWidget);
    await tester.tapText(S.upToPiste(Difficulty.easy));
    expect(find.byType(WayPage), findsOneWidget);
  });

  test('a piste in sections begins where no other section leads to', () {
    Piste section(String id, double from, double to) => Piste(
      id: id,
      difficulty: Difficulty.easy,
      ref: '7',
      line: [GeoPoint(47 - from, 10), GeoPoint(47 - to, 10)],
      areaIds: const [],
    );
    final goal = WayGoal.piste('Piste 7', [
      section('lower', 0.01, 0.02),
      section('upper', 0, 0.01),
    ]);
    expect(goal.places, [const GeoPoint(47, 10)]);
  });
}
