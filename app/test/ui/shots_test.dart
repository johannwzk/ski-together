import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

/// Opens every main screen; with SHOTS set to a folder it also saves pictures.
void main() {
  setUpUi();
  for (final (suffix, dark, scale) in [
    ('light', false, 1.0),
    ('dark', true, 1.0),
    ('large', false, 1.3),
  ]) {
    testWidgets('the three tabs, $suffix', (tester) async {
      await tester.openApp(dark: dark, textScale: scale);
      await tester.shoot('together-$suffix');
      await tester.tapText(S.tabDay);
      await tester.shoot('day-$suffix');
      await tester.tapText(S.tabHistory);
      await tester.shoot('history-$suffix');
    });
  }
}
