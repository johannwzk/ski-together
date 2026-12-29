import 'dart:ui' show Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/clock.dart';
import 'package:skitogether/ui/day/ski_plan.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/language.dart';
import 'package:skitogether/ui/settings/day_picker.dart';
import 'package:skitogether/ui/settings/ski_times_page.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

/// A Tuesday, before the lifts open.
final _morning = DateTime(2026, 12, 29, 8, 12);
final _times = SkiTimes(lastDay: DateTime(2027, 1, 3));

/// The day that starts by itself: how it is set, and what "My day" says about it.
void main() {
  setUpUi();

  group('the plan', () {
    SkiPlan at(DateTime now, {Set<int> days = SkiTimes.everyDay, DateTime? skipped}) => SkiPlan(
      SkiTimes(days: days, lastDay: DateTime(2027, 1, 3)),
      now: now,
      skipped: skipped,
    );

    test('today is ahead until it begins, on chosen days only', () {
      expect(at(_morning).ahead, isTrue);
      expect(at(DateTime(2026, 12, 29, 9)).ahead, isFalse);
      expect(at(_morning, days: {1, 3}).ahead, isFalse);
      expect(at(DateTime(2027, 1, 4, 8)).ahead, isFalse, reason: 'after the last day');
    });

    test('the next one is the next chosen day up to the last day', () {
      expect(at(_morning).next, DateTime(2026, 12, 30));
      expect(at(_morning).nextIsTomorrow, isTrue);
      expect(at(_morning, days: {6}).next, DateTime(2027, 1, 2));
      expect(at(_morning, days: {6}).nextIsTomorrow, isFalse);
      expect(at(_morning, days: {2}).next, isNull, reason: 'the last day is before that');
      expect(at(DateTime(2027, 1, 3, 17)).next, isNull);
    });

    test('a day skipped yesterday does not count today', () {
      expect(at(_morning, skipped: DateTime(2026, 12, 29)).skippedToday, isTrue);
      expect(at(_morning, skipped: DateTime(2026, 12, 28, 23)).skippedToday, isFalse);
    });
  });

  test('days are named briefly', () {
    expect(S.skiDays(SkiTimes.everyDay), 'Every day');
    expect(S.skiDays({1, 2, 3, 4, 5}), 'Mon–Fri');
    expect(S.skiDays({7, 6}), 'Sat, Sun');
    expect(S.skiDays({1, 3, 4, 5, 7}), 'Mon, Wed–Fri, Sun');
  });

  Future<DemoWorld> openDay(
    WidgetTester tester, {
    DateTime? now,
    SkiTimes? times,
    void Function(DemoWorld)? prepare,
  }) => tester.openApp(
    recording: false,
    onMap: false,
    now: now ?? _morning,
    prepare: (w) {
      w.skiTimes.times.value = times;
      prepare?.call(w);
    },
  );

  group('My day', () {
    testWidgets('says when it starts; today can be skipped and taken back', (tester) async {
      final world = await openDay(tester, times: _times);
      expect(find.text(S.skiTimesToday('9:00')), findsOneWidget);
      await tester.tapText(S.skipToday);
      expect(DateUtils.isSameDay(world.skiTimes.skipped.value, _morning), isTrue);
      expect(find.text(S.skiTimesSkipped), findsOneWidget);
      await tester.tapText(S.startAfterAll('9:00'));
      expect(world.skiTimes.skipped.value, isNull);
      expect(find.text(S.skiTimesToday('9:00')), findsOneWidget);
    });

    testWidgets('goes on with the clock', (tester) async {
      await openDay(tester, times: _times);
      uiNow = () => DateTime(2026, 12, 29, 16, 30);
      await tester.pump(const Duration(seconds: 21));
      expect(find.text(S.skiTimesToday('9:00')), findsNothing);
      expect(find.text(S.dayIdleTitle), findsOneWidget);
      expect(find.text(S.skiTimesTomorrow('9:00')), findsOneWidget);
    });

    testWidgets('names the next day when today is not one', (tester) async {
      await openDay(
        tester,
        times: SkiTimes(days: const {6, 7}, lastDay: _times.lastDay),
      );
      expect(find.text(S.dayIdleTitle), findsOneWidget);
      await tester.tapText(S.skiTimesNext(DateTime.saturday, '9:00'));
      expect(find.byType(SkiTimesPage), findsOneWidget);
    });

    testWidgets('does not promise what the phone does not allow', (tester) async {
      final world = await openDay(
        tester,
        times: _times,
        prepare: (w) => w.skiTimes.issues = [RecordingIssue.backgroundLocation],
      );
      expect(find.text(S.skiTimesToday('9:00')), findsNothing);
      expect(find.text(S.skiTimesMissingText('9:00')), findsOneWidget);
      await tester.tapText(S.fix);
      expect(find.byType(SkiTimesPage), findsOneWidget);
      world.skiTimes.issues = [];
      await tester.tapText(S.fix);
      expect(find.text(S.skiTimesMissing), findsNothing);
      // Without the notifications it starts all the same.
      world.skiTimes.issues = [RecordingIssue.notificationPermission];
      await tester.closeSheet();
      await world.skiTimes.skipToday(true);
      await world.skiTimes.skipToday(false);
      await tester.settle();
      expect(find.text(S.skiTimesToday('9:00')), findsOneWidget);
      world.skiTimes.issues = [
        RecordingIssue.notificationPermission,
        RecordingIssue.backgroundLocation,
      ];
      await world.skiTimes.skipToday(false);
      await world.skiTimes.save(SkiTimes(lastDay: DateTime(2027, 1, 2)));
      await tester.settle();
      expect(find.text(S.skiTimesMissingNoNotice), findsOneWidget);
    });

    group('after a day that was started by hand', () {
      Future<void> skiOneDay(WidgetTester tester) async {
        if (find.text(S.start).hitTestable().evaluate().isNotEmpty) await tester.tapText(S.start);
        await tester.tapText(S.stop);
        await tester.tapText(S.stopConfirm);
        await tester.settle();
      }

      testWidgets('offers it, until the times are set', (tester) async {
        final world = await tester.openApp(onMap: false);
        await skiOneDay(tester);
        await tester.scrollTo(S.skiTimesChoose);
        await tester.tapText(S.skiTimesChoose);
        await tester.tap(find.byType(Switch));
        await tester.settle();
        expect(world.skiTimes.times.value, isNotNull);
        await tester.closeSheet();
        expect(find.text(S.skiTimesOffer), findsNothing);
        expect(find.text(S.skiTimesTomorrow('9:00')), findsOneWidget);
        await world.skiTimes.save(null);
        await tester.settle();
        expect(find.text(S.skiTimesOffer), findsNothing, reason: 'switched off again');
      });

      testWidgets('offers it, until that is closed', (tester) async {
        final world = await tester.openApp(onMap: false);
        await skiOneDay(tester);
        // Only looked at: that is no answer.
        await tester.scrollTo(S.skiTimesChoose);
        await tester.tapText(S.skiTimesChoose);
        await tester.closeSheet();
        await tester.tap(find.byTooltip(S.notNow).hitTestable());
        await tester.settle();
        expect(find.text(S.skiTimesOffer), findsNothing);
        expect(world.settings.settings.value.skiTimesAsked, isTrue);
        await skiOneDay(tester);
        expect(find.text(S.showDay), findsOneWidget);
        expect(find.text(S.skiTimesOffer), findsNothing);
        await tester.tap(find.byTooltip(S.settings).hitTestable());
        await tester.settle();
        await tester.scrollTo(S.skiTimes);
      });
    });

    testWidgets('opens when the notification about the start is tapped', (tester) async {
      final world = await tester.openApp();
      await tester.tapText(S.tabHistory);
      world.skiTimes.showDay.value = true;
      await tester.settle();
      expect(find.text(S.maxSpeed).hitTestable(), findsOneWidget);
      expect(world.skiTimes.showDay.value, isFalse);
    });
  });

  group('the page', () {
    Future<DemoWorld> openPage(WidgetTester tester, {SkiTimes? times}) async {
      final world = await openDay(tester, times: times);
      await tester.tap(find.byTooltip(S.settings).hitTestable());
      await tester.settle();
      await tester.scrollTo(S.skiTimes);
      await tester.tapText(S.skiTimes);
      return world;
    }

    testWidgets('one switch is enough', (tester) async {
      final world = await openPage(tester);
      expect(find.byType(DayPicker), findsNothing);
      await tester.tap(find.byType(Switch));
      await tester.settle();
      final times = world.skiTimes.times.value!;
      expect((times.from, times.to, times.days), (540, 960, SkiTimes.everyDay));
      await tester.tap(find.byType(Switch));
      await tester.settle();
      expect(world.skiTimes.times.value, isNull);
    });

    testWidgets('days are switched one by one; one always stays', (tester) async {
      final semantics = tester.ensureSemantics();
      final world = await openPage(tester, times: _times);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Monday')).flagsCollection.isToggled,
        Tristate.isTrue,
      );
      for (final day in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri']) {
        await tester.tapText(day);
      }
      expect(world.skiTimes.times.value!.days, {6, 7});
      expect(find.textContaining('Sat, Sun from 9:00 to 16:00'), findsOneWidget);
      await tester.tapText('Sat');
      await tester.tapText('Sun');
      expect(world.skiTimes.times.value!.days, {7});
      semantics.dispose();
    });
  });

  for (final (suffix, dark, scale, size, speaks) in [
    ('light', false, 1.0, phone, Language.en),
    ('dark', true, 1.0, phone, Language.en),
    ('large', false, 1.3, phone, Language.de),
    ('small', false, 1.3, smallPhone, Language.fr),
  ]) {
    testWidgets('pictures, $suffix', (tester) async {
      final world = await tester.openApp(
        dark: dark,
        textScale: scale,
        size: size,
        speaks: speaks,
        recording: false,
        onMap: false,
        now: _morning,
        prepare: (w) => w.skiTimes.times.value = _times,
      );
      await tester.shoot('ski-times-ahead-$suffix');
      await tester.tapText(S.skipToday);
      await tester.shoot('ski-times-skipped-$suffix');
      await world.skiTimes.skipToday(false);
      await world.skiTimes.save(SkiTimes(days: const {6, 7}, lastDay: _times.lastDay));
      await tester.settle();
      await tester.shoot('ski-times-weekend-$suffix');
      world.skiTimes.issues = [RecordingIssue.backgroundLocation];
      await world.skiTimes.save(_times);
      await tester.settle();
      await tester.shoot('ski-times-missing-$suffix');
      await tester.tapText(S.fix);
      await tester.shoot('ski-times-page-missing-$suffix');
      world.skiTimes.issues = [];
      await tester.scrollTo(S.fix);
      await tester.tapText(S.fix);
      await tester.drag(find.byType(ListView).hitTestable(), const Offset(0, 800));
      await tester.settle();
      await tester.shoot('ski-times-page-$suffix');
      await tester.tap(find.byType(Switch));
      await tester.settle();
      await tester.shoot('ski-times-off-$suffix');
    });

    testWidgets('picture of the evening, $suffix', (tester) async {
      await tester.openApp(dark: dark, textScale: scale, size: size, speaks: speaks, onMap: false);
      await tester.tapText(S.stop);
      await tester.tapText(S.stopConfirm);
      await tester.settle();
      await tester.scrollTo(S.skiTimesChoose);
      await tester.shoot('ski-times-offer-$suffix');
    });
  }
}
