import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/clock.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/map/map_hit.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/panel.dart';
import 'package:skitogether/ui/together/suggested_place.dart';

import 'harness.dart';

/// Agreeing on a place, from the panel at rest to the pin.
void main() {
  setUpUi();
  for (final (suffix, dark, scale) in [
    ('light', false, 1.0),
    ('dark', true, 1.0),
    ('large', false, 1.3),
  ]) {
    testWidgets('where to meet is one tap away, $suffix', (tester) async {
      final world = await tester.openApp(dark: dark, textScale: scale);
      final button = tester.getRect(find.text(S.whereToMeet).hitTestable());
      expect(button.bottom, lessThan(tester.getRect(find.byType(TogetherPanel)).bottom - 10));
      await tester.tapText(S.whereToMeet);
      await tester.shoot('ask-meet-$suffix');
      expect(find.text(S.change).hitTestable(), findsOneWidget);
      await tester.tapText(S.change);
      await tester.shoot('hardest-$suffix');
      await tester.tapText(S.difficultyColors[Difficulty.easy]!);
      expect(world.settings.settings.value.maxDifficulty, Difficulty.easy);
      expect(find.text(S.youSki(Difficulty.easy)), findsOneWidget);
      await tester.closeSheet();
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('meeting for lunch, $suffix', (tester) async {
      final world = await tester.openApp(dark: dark, textScale: scale);
      await tester.tapText(S.whereToMeet);
      await tester.tapText(S.meetRestaurants);
      final places = tester.widgetList<SuggestedPlace>(find.byType(SuggestedPlace)).toList();
      expect(places, isNotEmpty);
      expect(places.map((p) => p.suggestion.hut), everyElement(isNotNull));
      await tester.shoot('ask-restaurant-$suffix');
      await tester.tapText(S.meetHere);
      expect(world.group.view.value.group!.meet?.label, places.first.suggestion.hut!.name);
    });

    testWidgets('another place asks first, $suffix', (tester) async {
      final world = await tester.openApp(dark: dark, textScale: scale);
      String? place() => world.group.view.value.group!.meet?.label;
      Future<void> meetAt(SkiPlace p) async {
        tester.widget<SkiMapView>(find.byType(SkiMapView)).onTap!(MapHit(place: p));
        await tester.settle();
        await tester.tapText(S.meetHere);
      }

      final [first, second, ...] = demoSkiMap.places
          .where((p) => p.kind != PlaceKind.toilets && p.name != null)
          .toList();
      await meetAt(first);
      expect(place(), first.name);
      expect(find.byType(BottomSheet), findsNothing);
      await tester.shoot('meet-set-$suffix');
      await meetAt(second);
      await tester.shoot('meet-replace-$suffix');
      expect(place(), first.name);
      await tester.tapText(S.meetKeep);
      expect(place(), first.name);
      await tester.tapText(S.meetHere);
      await tester.tapText(S.meetReplace);
      expect(place(), second.name);
      expect(find.byType(BottomSheet), findsNothing);
    });
  }

  testWidgets('yesterday’s meeting point is over, one made in the evening is not', (tester) async {
    final world = await tester.openApp();
    final [first, second, ...] = demoSkiMap.places
        .where((p) => p.kind != PlaceKind.toilets && p.name != null)
        .toList();
    GeoPoint? pin() => tester.widget<SkiMapView>(find.byType(SkiMapView)).scene.meet;
    final tile = find.text(first.name!, skipOffstage: false);
    await world.group.setMeet(first.point, first.name!);
    await tester.settle();
    expect(pin(), world.group.view.value.group!.meet!.geo);
    expect(tile, findsWidgets);
    expect(find.text(S.whereToMeet).hitTestable(), findsNothing);

    final evening = DateTime(demoNow.year, demoNow.month, demoNow.day, 20);
    uiNow = () => evening.add(const Duration(hours: 12));
    await tester.pump(const Duration(seconds: 16));
    await tester.settle();
    expect(pin(), isNull);
    expect(tile, findsNothing);
    expect(find.text(S.whereToMeet).hitTestable(), findsOneWidget);

    // It takes the place of none, so nobody is asked.
    tester.widget<SkiMapView>(find.byType(SkiMapView)).onTap!(MapHit(place: second));
    await tester.settle();
    await tester.tapText(S.meetHere);
    expect(world.group.view.value.group!.meet?.label, second.name);

    world.elapsed += evening.difference(world.now).inSeconds;
    await world.group.setMeet(first.point, first.name!);
    await tester.settle();
    expect(pin(), world.group.view.value.group!.meet!.geo);
  });

  testWidgets('nobody meets at the toilets', (tester) async {
    await tester.openApp();
    final toilets = SkiPlace(
      id: 'wc',
      kind: PlaceKind.toilets,
      point: demoSkiMap.places.first.point,
    );
    tester.widget<SkiMapView>(find.byType(SkiMapView)).onTap!(MapHit(place: toilets));
    await tester.settle();
    expect(find.text(S.placeKinds[PlaceKind.toilets]!), findsWidgets);
    expect(find.text(S.meetHere), findsNothing);
  });

  testWidgets('a day named after its date is called by its place', (tester) async {
    await tester.openApp(prepare: (w) => w.sessions.rename('demo-1', '2026-12-27'));
    await tester.tapText(S.tabHistory);
    expect(find.text('2026-12-27'), findsNothing);
    await tester.shoot('history-place');
    await tester.tap(find.text('27').hitTestable().first);
    await tester.settle();
    expect(find.text('2026-12-27'), findsNothing);
    expect(find.text('See'), findsOneWidget);
  });
}
