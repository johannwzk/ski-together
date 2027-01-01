import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/history/edit/track_scrubber.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

void main() {
  setUpUi();

  Future<DemoSessions> openDay(WidgetTester tester, {bool dark = false, double text = 1}) async {
    final world = await tester.openApp(dark: dark, recording: false, textScale: text);
    await tester.tapText(S.tabHistory);
    await tester.tapText('Fresh snow');
    return world.sessions;
  }

  Future<void> menu(WidgetTester tester, String entry) async {
    await tester.tap(find.byTooltip(S.more));
    await tester.settle();
    await tester.tapText(entry);
  }

  Future<void> edit(WidgetTester tester, String entry) async {
    await menu(tester, S.edit);
    await tester.tapText(entry);
  }

  SessionSummary day(DemoSessions all) =>
      all.sessions.value.singleWhere((s) => s.name == 'Fresh snow');

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';
    testWidgets('cuts the end off and brings it back, $suffix', (tester) async {
      final sessions = await openDay(tester, dark: dark);
      final before = day(sessions);
      await tester.tap(find.byTooltip(S.more));
      await tester.settle();
      await tester.shoot('edit-menu-$suffix');
      await tester.tapText(S.edit);
      expect(find.text(S.joinTitle), findsNothing, reason: 'the only one of its date');
      await tester.shoot('edit-choice-$suffix');
      await tester.tapText(S.cutTitle);
      expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);

      // Anywhere near the end takes hold of the end.
      final bar = tester.getRect(find.byType(TrackScrubber));
      await tester.dragFrom(Offset(bar.right - 50, bar.center.dy), const Offset(-90, 0));
      await tester.settle();
      await tester.tap(find.byTooltip('${S.cutStart}: ${S.minuteLater}'));
      await tester.settle();
      await tester.shoot('edit-cut-$suffix');
      await tester.tapText(S.save);

      final after = day(sessions);
      expect(after.start.difference(before.start).inSeconds, inInclusiveRange(1, 60));
      expect(before.end.difference(after.end).inMinutes, greaterThan(30));
      expect(after.stats.descentM, lessThan(before.stats.descentM));
      expect(find.text(S.dayCut), findsOneWidget);
      await tester.shoot('edit-cut-done-$suffix');
      await tester.tapText(S.undo);
      expect(day(sessions).end, before.end);

      await edit(tester, S.cutTitle);
      await tester.dragFrom(Offset(bar.right - 50, bar.center.dy), const Offset(-90, 0));
      await tester.settle();
      await tester.tapText(S.save);
      await edit(tester, S.cutTitle);
      await tester.tapText(S.cutWhole);
      await tester.tapText(S.save);
      expect((day(sessions).start, day(sessions).end), (before.start, before.end));
    });

    testWidgets('splits a day at its break and joins it again, $suffix', (tester) async {
      final sessions = await openDay(tester, dark: dark);
      final before = day(sessions);
      await edit(tester, S.splitTitle);
      await tester.shoot('edit-split-$suffix');
      await tester.tapText(S.splitSave);
      final parts = sessions.sessions.value.where((s) => s.name == 'Fresh snow').toList();
      expect(parts, hasLength(2));
      expect(find.text(S.daySplit), findsOneWidget);
      await tester.shoot('edit-split-done-$suffix');

      await tester.tapText('Fresh snow');
      await edit(tester, S.joinTitle);
      await tester.shoot('edit-join-$suffix');
      await tester.tap(find.byType(ListTile).hitTestable().last);
      await tester.settle();
      final joined = day(sessions);
      expect((joined.start, joined.end), (before.start, before.end));
      expect(find.text(S.dayJoined), findsOneWidget);
    });
  }

  testWidgets('the buttons for the minutes stay under the finger', (tester) async {
    await openDay(tester);
    await edit(tester, S.cutTitle);
    final later = find.byTooltip('${S.cutStart}: ${S.minuteLater}');
    final place = tester.getCenter(later);
    expect(find.text(S.cutWhole).hitTestable(), findsNothing);
    await tester.tapAt(place);
    await tester.settle();
    expect(find.text(S.cutWhole).hitTestable(), findsOneWidget);
    expect(tester.getCenter(later), place);
  });

  testWidgets('deletes a day at once, and undo brings it back', (tester) async {
    final sessions = await openDay(tester);
    final count = sessions.sessions.value.length;
    await menu(tester, S.delete);
    expect(sessions.sessions.value, hasLength(count - 1));
    expect(find.text('Fresh snow'), findsNothing);
    await tester.tapText(S.undo);
    expect(find.text('Fresh snow'), findsOneWidget);
  });

  Future<DemoSessions> openList(WidgetTester tester, {bool dark = false, double text = 1}) async {
    final world = await tester.openApp(dark: dark, recording: false, textScale: text);
    await tester.tapText(S.tabHistory);
    return world.sessions;
  }

  Future<void> hold(WidgetTester tester, String entry) async {
    await tester.longPress(find.text('Fresh snow'));
    await tester.settle();
    await tester.tapText(entry);
  }

  testWidgets('a day in the list has the same menu under a finger that stays', (tester) async {
    final sessions = await openList(tester);
    final before = sessions.sessions.value.length;
    await tester.longPress(find.text('Fresh snow'));
    await tester.settle();
    await tester.shoot('hold-menu');
    for (final entry in [S.rename, S.edit, S.delete]) {
      expect(find.text(entry), findsOneWidget);
    }
    await tester.tapText(S.delete);
    expect(sessions.sessions.value, hasLength(before - 1));
    await tester.tapText(S.undo);

    await hold(tester, S.edit);
    await tester.tapText(S.splitTitle);
    await tester.tapText(S.splitSave);
    expect(find.text('Fresh snow'), findsNWidgets(2), reason: 'still on the list');
    await tester.tapText(S.undo);

    await hold(tester, S.rename);
    await tester.enterText(find.byType(TextField), 'Powder');
    await tester.tapText(S.save);
    expect(find.text('Powder'), findsOneWidget);
  });

  /// Below all days, once "Day deleted" is gone again.
  Future<void> findBin(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 9));
    await tester.settle();
    await tester.scrollTo(S.binTitle);
  }

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';
    testWidgets('the bin brings a day back or deletes it for good, $suffix', (tester) async {
      final sessions = await openList(tester, dark: dark);
      final before = sessions.sessions.value.length;
      final bin = find.text(S.binTitle, skipOffstage: false);
      expect(bin, findsNothing);
      await hold(tester, S.delete);
      await findBin(tester);
      await tester.shoot('bin-tile-$suffix');
      await tester.tapText(S.binTitle);
      await tester.shoot('bin-$suffix');
      await tester.tapText(S.bringBack);
      // Nothing left there: back to the days.
      expect(bin, findsNothing);
      expect(find.text(S.dayBack), findsOneWidget);
      expect(sessions.sessions.value, hasLength(before));

      await tester.ensureVisible(find.text('Fresh snow'));
      await tester.settle();
      await hold(tester, S.delete);
      await findBin(tester);
      await tester.tapText(S.binTitle);
      await tester.tapText(S.deleteForGood);
      await tester.shoot('bin-sure-$suffix');
      await tester.tapText(S.cancel);
      expect(sessions.deleted.value, hasLength(1));
      await tester.tapText(S.deleteForGood);
      await tester.tapText(S.deleteForGood);
      expect(sessions.deleted.value, isEmpty);
      expect(bin, findsNothing);
    });
  }

  testWidgets('large text fits', (tester) async {
    await openDay(tester, text: 1.6);
    await edit(tester, S.cutTitle);
    await tester.shoot('edit-cut-large');
    expect(tester.takeException(), isNull);
  });
}
