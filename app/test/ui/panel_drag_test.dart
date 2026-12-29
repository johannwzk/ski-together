import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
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

  /// A finger going up through the middle of the panel, or down again if [back],
  /// [onTheWay] halfway.
  Future<void> swipe(WidgetTester tester, {bool back = false, VoidCallback? onTheWay}) async {
    final finger = await tester.startGesture(Offset(192, back ? top(tester) + 80 : 604));
    for (var i = 0; i < 20; i++) {
      await finger.moveBy(Offset(0, back ? 21 : -21));
      await tester.pump(const Duration(milliseconds: 15));
      if (i == 9) onTheWay?.call();
    }
    await finger.up();
    await tester.settle();
  }

  Future<DemoWorld> watchLenaAndComeBack(WidgetTester tester) async {
    final world = await tester.openApp();
    await swipe(tester);
    await tester.tapText('Lena');
    await tester.tapText(S.tabDay);
    await tester.tapText(S.tabTogether);
    return world;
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
    final rest = top(tester);
    await swipe(tester);
    final up = top(tester);
    await swipe(tester, back: true);
    expect(top(tester), rest);
    await swipe(tester, onTheWay: world.tick);
    expect(top(tester), up);
  });
}
