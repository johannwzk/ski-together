import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skitogether/ui/day/dashboard.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/history/history_tab.dart';
import 'package:skitogether/ui/recording/record_controls.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/meet_point_sheet.dart';

import 'harness.dart';
import 'painted_map.dart';

void main() {
  setUpUi();

  String tabOf(WidgetTester tester) {
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    return (bar.destinations[bar.selectedIndex] as NavigationDestination).label;
  }

  Future<void> swipe(WidgetTester tester, Finder from, double dx) async {
    await tester.fling(from.hitTestable().first, Offset(dx, 0), 900);
    await tester.settle();
  }

  testWidgets('swiping moves between the tabs, and the map is never built twice', (tester) async {
    await tester.openApp(onMap: false);
    expect(tabOf(tester), S.tabDay);
    final map = tester.state(find.byType(PaintedMap, skipOffstage: false));

    await swipe(tester, find.byType(Dashboard), -250);
    expect(tabOf(tester), S.tabHistory);
    await swipe(tester, find.byType(HistoryTab), 250);
    expect(tabOf(tester), S.tabDay);
    await swipe(tester, find.byType(Dashboard), 250);
    expect(tabOf(tester), S.tabTogether);
    expect(tester.state(find.byType(PaintedMap)), same(map));

    // The map keeps every drag for itself; the panel and the bar move the page.
    await tester.flingFrom(const Offset(200, 260), const Offset(-250, 0), 900);
    await tester.settle();
    expect(tabOf(tester), S.tabTogether);
    await swipe(tester, find.byType(BigButton), -250);
    expect(tabOf(tester), S.tabDay);
    await swipe(tester, find.byType(NavigationBar), 250);
    expect(tabOf(tester), S.tabTogether);
  });

  testWidgets('a swipe over the buttons on the map turns no page', (tester) async {
    await tester.openApp();
    for (final label in [S.locateMe, S.search]) {
      await swipe(tester, find.byTooltip(label), -250);
      expect(tabOf(tester), S.tabTogether);
    }
  });

  testWidgets('friends are watched only while the map with them is what one sees', (tester) async {
    final world = await tester.openApp(onMap: false);
    final watched = world.group.watched;
    expect(watched.value, isFalse);
    await tester.tapText(S.tabTogether);
    expect(watched.value, isTrue);
    for (final label in [S.layers, S.search]) {
      await tester.tap(find.byTooltip(label).hitTestable());
      await tester.settle();
      expect(watched.value, isFalse);
      await tester.closeSheet();
      expect(watched.value, isTrue);
    }
    await swipe(tester, find.byType(BigButton), -250);
    expect(watched.value, isFalse);
  });

  testWidgets('back leads to My day, and from there out of the app', (tester) async {
    await tester.openApp();
    for (final tab in [S.tabTogether, S.tabHistory]) {
      await tester.tapText(tab);
      await tester.binding.handlePopRoute();
      await tester.settle();
      expect(tabOf(tester), S.tabDay);
    }
    final shell = tester.widgetList<PopScope>(find.byType(PopScope, skipOffstage: false));
    expect(shell.every((s) => s.canPop), isTrue);
  });

  testWidgets('back first lets go of a friend', (tester) async {
    await tester.openApp();
    await tester.pullUpPanel();
    await tester.tapText('Lena');
    expect(find.text(S.meetThere), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.settle();
    expect(tabOf(tester), S.tabTogether);
    expect(find.text(S.meetThere), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.settle();
    expect(tabOf(tester), S.tabDay);
  });

  testWidgets('the notification about the meeting point leads to it', (tester) async {
    for (final before in [false, true]) {
      final world = await tester.openApp(
        onMap: false,
        prepare: (w) {
          w.group.setMeet(demoSkiMap.lifts.first.top, 'Gratli');
          w.group.showMeet.value = before;
        },
      );
      if (!before) {
        await tester.tap(find.byTooltip(S.settings).hitTestable());
        await tester.settle();
        world.group.showMeet.value = true;
        await tester.settle();
      }
      expect(tabOf(tester), S.tabTogether);
      expect(find.byType(MeetPointSheet), findsOneWidget);
      expect(world.group.showMeet.value, isFalse);
      await tester.closeSheet();
      await tester.pumpWidget(const SizedBox());
    }
  });

  for (final inGroup in [true, false]) {
    testWidgets('Start on the map, ${inGroup ? 'with friends' : 'alone'}', (tester) async {
      await tester.openApp(inGroup: inGroup, recording: false);
      await tester.tapText(S.start);
      expect(tabOf(tester), inGroup ? S.tabTogether : S.tabDay);
    });
  }
}
