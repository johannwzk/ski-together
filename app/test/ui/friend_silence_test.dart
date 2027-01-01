import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/clock.dart';
import 'package:skitogether/ui/services.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/friend_status.dart';

import 'harness.dart';

/// What is said about a friend who was skiing and is not heard of any more.
void main() {
  setUpUi();

  testWidgets('a silence is explained as far as it is known', (tester) async {
    final world = await tester.openApp();
    final fmt = tester.element(find.byType(Scaffold).first).fmt;
    FriendNow friend(int minutes, {bool saver = false, int battery = 80}) => FriendNow(
      Member(
        id: 'x',
        name: 'Lena',
        color: 1,
        position: LivePosition(
          lat: 10,
          lon: 10,
          speed: 9,
          battery: battery,
          batterySaver: saver,
          time: uiNow().subtract(Duration(minutes: minutes)),
          activity: const Activity(kind: ActivityKind.run),
        ),
      ),
      world.mapData,
      fmt,
    );

    final ago = S.ago('14 min');
    final saving = friend(14, saver: true);
    expect(saving.status, S.lastSeenBatterySaver(ago));
    expect(saving.guess, isNull);

    final silent = friend(14);
    expect(silent.status, S.lastSeen(ago));
    expect(silent.guess, S.silentGuess);

    expect(friend(14, battery: 9).status, S.lastSeenBattery(ago, 9));
    expect(friend(14, battery: 9).guess, isNull);

    // While they are seen it does not matter.
    expect(friend(0, saver: true).hint, isNull);
    expect(friend(0).guess, isNull);
  });
}
