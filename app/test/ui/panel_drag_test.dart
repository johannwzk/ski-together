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

  /// A finger going up through the middle of the panel, [onTheWay] halfway.
  Future<void> swipeUp(WidgetTester tester, {VoidCallback? onTheWay}) async {
    final finger = await tester.startGesture(const Offset(192, 604));
    for (var i = 0; i < 20; i++) {
      await finger.moveBy(const Offset(0, -21));
      await tester.pump(const Duration(milliseconds: 15));
      if (i == 9) onTheWay?.call();
    }
    await finger.up();
    await tester.settle();
  }

  Future<DemoWorld> watchLenaAndComeBack(WidgetTester tester) async {
    final world = await tester.openApp();
    await swipeUp(tester);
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
    await swipeUp(tester);
    expect(top(tester), lessThan(rest - 100));
    expect(find.text('Plan a route').hitTestable(), findsOneWidget);
  });

  testWidgets('a swipe right after back is not taken back', (tester) async {
    await watchLenaAndComeBack(tester);
    final before = top(tester);
    await tester.binding.handlePopRoute();
    await swipeUp(tester);
    expect(top(tester), lessThan(before - 100));
    expect(find.text('Plan a route').hitTestable(), findsOneWidget);
  });

  testWidgets('the panel follows the finger while new positions come in', (tester) async {
    final world = await tester.openApp();
    final rest = top(tester);
    late double halfway;
    await swipeUp(
      tester,
      onTheWay: () {
        halfway = top(tester);
        world.tick();
      },
    );
    expect(halfway, lessThan(rest - 100));
    expect(top(tester), lessThan(halfway));
    expect(find.text('Plan a route').hitTestable(), findsOneWidget);
  });
}
