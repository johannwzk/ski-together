import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

/// Watches one friend after the other; with SHOTS set it also saves pictures.
void main() {
  setUpUi();
  for (final (suffix, dark, scale) in [
    ('light', false, 1.0),
    ('dark', true, 1.0),
    ('large', false, 1.3),
  ]) {
    testWidgets('watching friends, $suffix', (tester) async {
      await tester.openApp(dark: dark, textScale: scale);
      Future<void> watch(String name) async {
        await tester.pullUpPanel();
        await tester.tapText(name);
        expect(find.text(S.meetThere), findsOneWidget);
        await tester.shoot('watch-${name.toLowerCase()}-$suffix');
      }

      await watch('Jonas');
      await tester.pullUpPanel();
      await tester.shoot('watch-more-$suffix');
      await tester.scrollTo(S.meetThere);
      await tester.tapText(S.meetThere);
      await tester.shoot('watch-meet-$suffix');
      await tester.closeSheet();
      for (final name in ['Lena', 'Nora', 'Tobi']) {
        await tester.binding.handlePopRoute();
        await tester.settle();
        expect(find.text(S.meetThere), findsNothing);
        await watch(name);
      }
    });
  }
}
