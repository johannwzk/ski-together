import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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
}
