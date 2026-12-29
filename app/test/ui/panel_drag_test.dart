import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skitogether/ui/day/day_tab.dart';
import 'package:skitogether/ui/recording/record_controls.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/panel.dart';

import 'harness.dart';

void main() {
  setUpUi();

  double top(WidgetTester tester) => tester
      .getTopLeft(
        find.descendant(of: find.byType(TogetherPanel), matching: find.byType(BigButton)).first,
      )
      .dy;

  /// A finger going up through the middle of the panel.
  Future<void> swipe(WidgetTester tester) async {
    final finger = await tester.startGesture(const Offset(192, 604));
    for (var i = 0; i < 20; i++) {
      await finger.moveBy(const Offset(0, -21));
      await tester.pump(const Duration(milliseconds: 15));
    }
    await finger.up();
    await tester.settle();
  }

  Future<void> watchLenaAndComeBack(WidgetTester tester) async {
    await tester.openApp();
    await swipe(tester);
    await tester.tapText('Lena');
    await tester.tapText(S.tabDay);
    await tester.tapText(S.tabTogether);
  }

  testWidgets('the panel goes up after a friend, another tab and back', (tester) async {
    await watchLenaAndComeBack(tester);
    await tester.binding.handlePopRoute();
    await tester.settle();
    final rest = top(tester);
    await swipe(tester);
    expect(top(tester), lessThan(rest - 100));
    expect(find.text('Plan a route').hitTestable(), findsOneWidget);
  });

  testWidgets('a swipe right after back is not taken back', (tester) async {
    await watchLenaAndComeBack(tester);
    final before = top(tester);
    await tester.binding.handlePopRoute();
    await swipe(tester);
    expect(top(tester), lessThan(before - 100));
    expect(find.text('Plan a route').hitTestable(), findsOneWidget);
  });

  testWidgets('new positions on the way do not take the panel from the finger', (tester) async {
    final world = await tester.openApp();
    final finger = await tester.startGesture(const Offset(192, 604));
    Future<void> move() async {
      await finger.moveBy(const Offset(0, -20));
      await tester.pump(const Duration(milliseconds: 15));
    }

    for (var i = 0; i < 4; i++) {
      await move();
    }
    for (var i = 0; i < 6; i++) {
      final before = top(tester);
      world.tick();
      await move();
      expect(top(tester), closeTo(before - 20, 0.5));
    }
    await finger.up();
    await tester.settle();
  });

  testWidgets('new positions do not stop a scrolling friends list', (tester) async {
    final world = await tester.openApp(size: smallPhone, textScale: 1.3);
    await tester.pullUpPanel();
    final list = find
        .descendant(of: find.byType(TogetherPanel), matching: find.byType(Scrollable))
        .first;
    double scrolled() => tester.state<ScrollableState>(list).position.pixels;
    final start = scrolled();
    final finger = await tester.startGesture(tester.getCenter(list));
    for (var i = 0; i < 3; i++) {
      await finger.moveBy(const Offset(0, -20));
      await tester.pump(const Duration(milliseconds: 15));
    }
    expect(scrolled(), greaterThan(start));
    for (var i = 0; i < 5; i++) {
      final before = scrolled();
      world.tick();
      await finger.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 15));
      expect(scrolled(), closeTo(before + 10, 0.5));
    }
    final end = scrolled();
    await finger.up();
    world.tick();
    await tester.settle();
    expect(scrolled(), greaterThanOrEqualTo(end - 0.5));
  });

  testWidgets('new positions do not take a tab from the finger', (tester) async {
    final world = await tester.openApp(onMap: false);
    double left() => tester.getTopLeft(find.byType(DayTab, skipOffstage: false)).dx;
    final finger = await tester.startGesture(const Offset(60, 500));
    for (var i = 0; i < 2; i++) {
      await finger.moveBy(const Offset(20, 0));
      await tester.pump(const Duration(milliseconds: 15));
    }
    // Beyond the middle, where the other tab becomes the chosen one.
    for (var i = 0; i < 12; i++) {
      final before = left();
      world.tick();
      await finger.moveBy(const Offset(20, 0));
      await tester.pump(const Duration(milliseconds: 15));
      expect(left(), closeTo(before + 20, 0.5));
    }
    await finger.up();
    world.tick();
    await tester.settle();
    expect(left(), phone.width);
  });
}
