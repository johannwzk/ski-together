import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skitogether/ui/common/screen_clock.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/together_tab.dart';

import 'harness.dart';

class _Clock extends StatefulWidget {
  const _Clock();

  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> with ScreenClock {
  int calls = 0;

  @override
  Duration every = const Duration(seconds: 10);

  @override
  void onClock() => calls++;

  @override
  Widget build(BuildContext context) => const SizedBox();
}

/// Searching for ways in a pocket would only cost battery.
void main() {
  setUpUi();

  void go(WidgetTester tester, List<AppLifecycleState> states) =>
      states.forEach(tester.binding.handleAppLifecycleStateChanged);

  testWidgets('a clock runs only while its page is on screen', (tester) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(navigatorKey: navigator, home: const _Clock()));
    final clock = tester.state<_ClockState>(find.byType(_Clock));
    Future<int> callsWithin(int seconds) async {
      final before = clock.calls;
      for (var i = 0; i < seconds; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      return clock.calls - before;
    }

    expect(clock.calls, 1, reason: 'at once');
    expect(await callsWithin(30), 3);

    go(tester, [AppLifecycleState.inactive]);
    expect(await callsWithin(30), 3, reason: 'still visible, as below a phone call');
    go(tester, [AppLifecycleState.hidden, AppLifecycleState.paused]);
    expect(await callsWithin(60), 0);
    go(tester, [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);
    expect(await callsWithin(5), 1, reason: 'at once when back');
    expect(await callsWithin(30), 3);

    navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Text('above')));
    await callsWithin(2);
    expect(await callsWithin(60), 0);
    navigator.currentState!.pop();
    expect(await callsWithin(5), 1);

    clock
      ..every = const Duration(seconds: 2)
      ..restartClock();
    expect(await callsWithin(10), 5);
  });

  testWidgets('the map tab counts as hidden behind another tab', (tester) async {
    await tester.openApp();
    bool shown() =>
        TickerMode.valuesOf(tester.element(find.byType(TogetherTab, skipOffstage: false))).enabled;
    expect(shown(), isTrue);
    await tester.tapText(S.tabDay);
    expect(shown(), isFalse);
  });
}
