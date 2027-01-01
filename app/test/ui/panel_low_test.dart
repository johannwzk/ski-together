import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/app.dart';
import 'package:skitogether/ui/map/map_hit.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/recording/record_controls.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/friend_tile.dart';
import 'package:skitogether/ui/together/map_buttons.dart';
import 'package:skitogether/ui/together/panel.dart';

import 'harness.dart';
import 'painted_map.dart';

void main() {
  setUpUi();

  Finder inPanel(Finder what) =>
      find.descendant(of: find.byType(TogetherPanel), matching: what).hitTestable();
  double top(WidgetTester tester) => tester.getTopLeft(inPanel(find.byType(BigButton)).first).dy;
  double bottom(WidgetTester tester) => tester.getRect(find.byType(TogetherPanel)).bottom;

  Future<void> pullDown(WidgetTester tester) async {
    await tester.drag(inPanel(find.byType(BigButton)).first, const Offset(0, 260));
    await tester.settle();
  }

  /// Nothing but the buttons.
  void expectLow(WidgetTester tester) {
    expect(inPanel(find.byType(FriendTile)), findsNothing);
    expect(inPanel(find.byTooltip(S.more)), findsNothing);
    expect(top(tester), greaterThan(bottom(tester) - 92));
  }

  for (final (look, dark, scale, size) in [
    ('light', false, 1.0, phone),
    ('dark', true, 1.0, phone),
    ('large', false, 1.3, phone),
    ('small', false, 1.0, smallPhone),
  ]) {
    testWidgets('pulled down only the buttons are left, $look', (tester) async {
      await tester.openApp(dark: dark, textScale: scale, size: size);
      await tester.shoot('panel-middle-$look');
      await pullDown(tester);
      await tester.shoot('panel-low-$look');
      expectLow(tester);
      for (final label in [S.search, S.layers, S.fitAll, S.locateMe]) {
        expect(find.byTooltip(label).hitTestable(), findsOneWidget, reason: label);
      }
      // They ride on the panel.
      final lowest = tester.getRect(find.byTooltip(S.locateMe)).bottom;
      expect(top(tester) - lowest, lessThan(60));
      expect(find.byType(MapCredits).hitTestable(), findsOneWidget);
    });

    testWidgets('who needs help is seen all the way down, $look', (tester) async {
      final world = await tester.openApp(dark: dark, textScale: scale, size: size);
      await pullDown(tester);
      world.group.needHelp('nora');
      await tester.settle();
      await tester.shoot('panel-low-help-$look');
      final tile = inPanel(find.byType(FriendTile));
      expect(tile, findsOneWidget);
      expect(tester.getRect(tile).bottom, lessThanOrEqualTo(bottom(tester) + 1));
      expect(inPanel(find.byTooltip(S.more)), findsNothing);
      await tester.tap(tile);
      await tester.settle();
      expect(inPanel(find.byTooltip(S.back)), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.settle();
      world.group.endHelpOf('nora');
      await tester.settle();
      expectLow(tester);
    });
  }

  testWidgets('a possible accident is seen on the map and all the way down', (tester) async {
    final world = await tester.openApp();
    await pullDown(tester);
    world.group.knock('nora');
    await tester.settle();
    await tester.shoot('panel-low-accident');
    final map = tester.state<PaintedMapState>(find.byType(PaintedMap));
    expect(map.markers.standOut.single.name, 'Nora');
    expect(inPanel(find.byType(FriendTile)), findsOneWidget);
    expect(inPanel(find.text(S.possibleAccident)), findsOneWidget);
    expect(inPanel(find.textContaining(S.takingBreak)), findsNothing);

    // Somebody looks after them.
    final place = world.group.view.value.others.firstWhere((m) => m.id == 'nora').position!.geo;
    world.group.standAt('jonas', place);
    await tester.settle();
    expect(map.markers.standOut, isEmpty);
    expectLow(tester);
  });

  for (final (look, hidden) in [
    ('no_numbers', {ShownPart.onMap}),
    ('simple', ShownPart.simple),
  ]) {
    testWidgets('pulled down it also works with less shown, $look', (tester) async {
      final world = await tester.openApp(
        prepare: (w) {
          final settings = w.settings.settings;
          settings.value = settings.value.copyWith(hidden: hidden);
        },
      );
      await pullDown(tester);
      expectLow(tester);
      await tester.shoot('panel-low-$look');
      for (final label in [S.search, S.layers, S.fitAll, S.locateMe]) {
        expect(find.byTooltip(label).hitTestable(), findsOneWidget, reason: label);
      }
      world.group.needHelp('nora');
      await tester.settle();
      expect(inPanel(find.byType(FriendTile)), findsOneWidget);
      await tester.tap(inPanel(find.byType(FriendTile)));
      await tester.settle();
      expect(inPanel(find.byTooltip(S.back)), findsOneWidget);
    });
  }

  testWidgets('the middle leaves the map more room than the panel takes', (tester) async {
    await tester.openApp();
    final panel = bottom(tester) - top(tester);
    expect(panel, lessThan(bottom(tester) * 0.42));
  });

  testWidgets('it stays down on another tab, after a friend, and after a restart', (tester) async {
    final world = await tester.openApp();
    await pullDown(tester);
    expect(world.settings.settings.value.panelLow, isTrue);
    await tester.tapText(S.tabDay);
    await tester.tapText(S.tabTogether);
    expectLow(tester);

    final lena = tester.widget<SkiMapView>(find.byType(SkiMapView)).people.value.people.first;
    tester.widget<SkiMapView>(find.byType(SkiMapView)).onTap!(MapHit(person: lena));
    await tester.settle();
    expect(top(tester), lessThan(bottom(tester) - 200));
    await tester.binding.handlePopRoute();
    await tester.settle();
    expectLow(tester);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(SkiApp(services: world.services));
    await tester.settle();
    await tester.tapText(S.tabTogether);
    expectLow(tester);

    await tester.tapAt(Offset(phone.width / 2, top(tester) - 12));
    await tester.settle();
    expect(top(tester), lessThan(bottom(tester) - 200));
    expect(world.settings.settings.value.panelLow, isFalse);
  });

  testWidgets('a new group or meeting point does not raise it', (tester) async {
    final world = await tester.openApp();
    await pullDown(tester);
    for (var i = 0; i < 4; i++) {
      world.tick(20);
      await tester.settle();
      expectLow(tester);
    }
  });

  testWidgets('all the way down the phone tells what the panel does not', (tester) async {
    final world = await tester.openApp();
    final watched = world.group.watched;
    expect(watched.value, isTrue);
    await pullDown(tester);
    expect(watched.value, isFalse);
    await tester.drag(inPanel(find.byType(BigButton)).first, const Offset(0, -200));
    await tester.settle();
    expect(watched.value, isTrue);
  });
}
