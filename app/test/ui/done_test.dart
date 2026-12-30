import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/settings/about_page.dart';
import 'package:skitogether/ui/settings/how_page.dart';
import 'package:skitogether/ui/settings/settings_page.dart';
import 'package:skitogether/ui/settings/ski_times_page.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

void main() {
  setUpUi();

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.byTooltip(S.settings).hitTestable());
    await tester.settle();
  }

  testWidgets('Done at the bottom goes back from every page of the settings', (tester) async {
    await tester.openApp(onMap: false, size: smallPhone);
    await openSettings(tester);
    final places = <Rect>{};
    for (final (link, page, picture) in [
      (S.skiTimes, SkiTimesPage, 'done-ski-times'),
      (S.howTitle, HowPage, 'done-how'),
      (S.about, AboutPage, 'done-about'),
    ]) {
      await tester.scrollTo(link);
      await tester.tapText(link);
      expect(find.byType(page), findsOneWidget);
      await tester.shoot(picture);
      places.add(tester.getRect(find.widgetWithText(FilledButton, S.done).hitTestable()));
      await tester.tapText(S.done);
      expect(find.byType(page), findsNothing);
      expect(find.byType(SettingsPage), findsOneWidget);
    }
    places.add(tester.getRect(find.widgetWithText(FilledButton, S.done).hitTestable()));
    expect(places, hasLength(1), reason: 'the thumb finds it in the same place everywhere');
    expect(places.single.height, greaterThanOrEqualTo(64));
    await tester.tapText(S.done);
    expect(find.byType(SettingsPage), findsNothing);
    expect(find.text(S.tabDay).hitTestable(), findsWidgets);
  });

  testWidgets('it keeps what was chosen and typed', (tester) async {
    final world = await tester.openApp(onMap: false);
    await openSettings(tester);
    await tester.scrollTo(S.unitNames[Units.imperial]!);
    await tester.tapText(S.unitNames[Units.imperial]!);
    await tester.drag(find.byType(ListView).hitTestable(), const Offset(0, 2000));
    await tester.settle();
    await tester.enterText(find.byType(TextField), 'Alexandra');
    await tester.tapText(S.done);
    final kept = world.settings.settings.value;
    expect(kept.units, Units.imperial);
    expect(kept.name, 'Alexandra');
  });
}
