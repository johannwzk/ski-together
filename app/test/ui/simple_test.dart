import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/common/measure_text.dart';
import 'package:skitogether/ui/day/dashboard.dart';
import 'package:skitogether/ui/day/shown_offer.dart';
import 'package:skitogether/ui/day/simple_numbers.dart';
import 'package:skitogether/ui/day/timeline_bar.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/help/help_band.dart';
import 'package:skitogether/ui/history/bests_page.dart';
import 'package:skitogether/ui/history/notes/day_notes.dart';
import 'package:skitogether/ui/history/recap/recap_picture.dart';
import 'package:skitogether/ui/history/simple_day.dart';
import 'package:skitogether/ui/history/track_charts.dart';
import 'package:skitogether/ui/history/track_slider.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/quick_stats.dart';

import 'harness.dart';

const _looks = [
  ('light', false, 1.0, phone),
  ('dark', true, 1.0, phone),
  ('large', false, 1.5, phone),
  ('small', true, 1.0, smallPhone),
];

void main() {
  setUpUi();

  void simple(DemoWorld world) {
    final settings = world.settings.settings;
    settings.value = settings.value.copyWith(hidden: ShownPart.simple);
  }

  /// Lets the day go on until the person is on a lift, or not.
  Future<void> goOn(WidgetTester tester, DemoWorld world, {required bool lift}) async {
    for (var i = 0; i < 400 && (world.recorder.live.value.liftTopAt != null) != lift; i++) {
      world.tick(10);
    }
    expect(world.recorder.live.value.liftTopAt != null, lift);
    await tester.settle();
  }

  for (final (look, dark, scale, size) in _looks) {
    Future<DemoWorld> open(WidgetTester tester, {bool onMap = false, bool recording = true}) =>
        tester.openApp(
          dark: dark,
          textScale: scale,
          size: size,
          onMap: onMap,
          recording: recording,
          prepare: simple,
        );

    testWidgets('my day is two numbers, $look', (tester) async {
      final world = await open(tester);
      expect(find.byType(SimpleNumbers), findsOneWidget);
      expect(find.byType(MeasureText).hitTestable(), findsNWidgets(2));
      expect(find.byType(Dashboard), findsNothing);
      expect(find.byType(TimelineBar), findsNothing);
      expect(find.byType(ShownOffer), findsNothing);
      await tester.shoot('simple-day-$look');

      world.recorder.gpsOk = false;
      await tester.settle();
      expect(find.text(S.noGps).hitTestable(), findsOneWidget, reason: 'warnings stay');
      await tester.shoot('simple-day-no-gps-$look');
      world.recorder.gpsOk = true;
      await tester.tapText(S.pause);
      expect(find.text(S.pausedText).hitTestable(), findsOneWidget);
      expect(
        tester.getRect(find.byType(MeasureText).hitTestable().last).bottom,
        lessThan(tester.getRect(find.text(S.resume).hitTestable()).top),
        reason: 'both numbers without scrolling',
      );
      expect(find.byType(MeasureText).hitTestable(), findsNWidgets(2));
      await tester.shoot('simple-day-paused-$look');

      await world.recorder.stop();
      await tester.settle();
      expect(find.byType(Dashboard), findsNothing);
      expect(find.byType(SimpleNumbers), findsOneWidget);
      await tester.shoot('simple-day-after-$look');
    });

    testWidgets('the map has the room, but for the top of the lift, $look', (tester) async {
      final world = await open(tester, onMap: true);
      await goOn(tester, world, lift: false);
      expect(find.byType(QuickStats), findsNothing);
      await tester.shoot('simple-together-$look');
      await goOn(tester, world, lift: true);
      expect(find.text(S.topIn).hitTestable(), findsOneWidget);
      expect(find.text(S.altitude).hitTestable(), findsNothing);
      await tester.shoot('simple-together-lift-$look');
      world.recorder.gpsOk = false;
      await tester.settle();
      expect(find.text(S.noGps).hitTestable(), findsOneWidget);
      await tester.shoot('simple-together-no-gps-$look');
      world.recorder.gpsOk = true;
      await tester.tapText(S.pause);
      expect(find.text(S.pausedText).hitTestable(), findsOneWidget);
    });

    testWidgets('the days are just as calm, $look', (tester) async {
      await open(tester, recording: false);
      await tester.tapText(S.tabHistory);
      expect(find.byType(BestsTile), findsNothing);
      expect(find.text(S.descentLabel), findsNothing);
      expect(find.text(S.runs), findsNothing);
      await tester.shoot('simple-history-$look');
      await tester.scrollTo('Fresh snow');
      await tester.tapText('Fresh snow');
      final page = find.byType(SimpleDay);
      expect(page, findsOneWidget);
      Finder inside(Finder what) => find.descendant(of: page, matching: what, skipOffstage: false);
      expect(inside(find.byType(MeasureText)), findsNWidgets(2));
      expect(inside(find.byType(DayNotes)), findsOneWidget);
      expect(inside(find.byType(TrackCharts)), findsNothing);
      expect(inside(find.byType(TimelineBar)), findsNothing);
      expect(inside(find.text(S.speed)), findsNothing, reason: 'nothing to colour the track by');
      await tester.shoot('simple-session-$look');

      final slider = find.descendant(of: page, matching: find.byType(TrackSlider));
      final cursor = tester.widget<TrackSlider>(slider).cursor, before = cursor.value;
      await tester.tap(find.byTooltip(S.replayStart));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(cursor.value, greaterThan(before), reason: 'the day can still be played');
      await tester.shoot('simple-replay-$look');
      await tester.tap(find.byTooltip(S.replayPause));

      await tester.tap(find.byTooltip(S.shareDay));
      await tester.settle();
      final picture = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<RecapPicture>()
          .single;
      expect(picture.simple, isTrue);
      await tester.shoot('simple-share-$look');
    });

    testWidgets('it is near the top of the settings, $look', (tester) async {
      final world = await open(tester);
      await tester.tap(find.byTooltip(S.settings).hitTestable());
      await tester.settle();
      await tester.scrollTo(S.simpleMode);
      await tester.shoot('simple-settings-$look');
      await tester.tapText(S.showEverything);
      expect(world.settings.settings.value.hidden, isEmpty);
      await tester.tapText(S.done);
      expect(find.byType(Dashboard), findsOneWidget, reason: 'everything is there again');
      expect(find.byType(SimpleNumbers), findsNothing);
    });

    testWidgets('it is offered below all the numbers, $look', (tester) async {
      final world = await tester.openApp(dark: dark, textScale: scale, size: size, onMap: false);
      await tester.scrollTo(S.shownOffer);
      await tester.drag(find.text(S.shownOffer).hitTestable(), const Offset(0, -400));
      await tester.settle();
      await tester.shoot('simple-offer-$look');
      await tester.tapText(S.shownOffer);
      await tester.tapText(S.simpleMode);
      expect(world.settings.settings.value.simple, isTrue);
      await tester.shoot('simple-on-$look');
      await tester.tapText(S.done);
      expect(find.byType(SimpleNumbers), findsOneWidget);
    });
  }

  testWidgets('switched off, a day has its colours and charts', (tester) async {
    final world = await tester.openApp(recording: false, onMap: false, prepare: simple);
    await tester.tapText(S.tabHistory);
    await tester.tapText('Fresh snow');
    Set<Color> runs() => {
      for (final line
          in tester.widget<SkiMapView>(find.byType(SkiMapView).hitTestable()).scene.track)
        line.color,
    };
    expect(runs().length, lessThanOrEqualTo(2), reason: 'runs and lifts');
    simpleOff(world);
    await tester.settle();
    expect(runs().length, greaterThan(2));
    expect(find.byType(SimpleDay), findsNothing);
    await tester.scrollTo(S.chartTitle);
    expect(find.byType(TrackCharts), findsOneWidget);
  });

  testWidgets('calls for help are seen as always', (tester) async {
    final world = await tester.openApp(prepare: simple);
    world.group.needHelp('tobi');
    await tester.settle();
    expect(find.text(S.friendNeedsHelp(S.justNow)).hitTestable(), findsOneWidget);
    await tester.shoot('simple-help');
    world.group.endHelpOf('tobi');
    await world.group.callForHelp(const GeoPoint(47.0721, 10.4419), accuracy: 6);
    await tester.tapText(S.tabDay);
    expect(find.descendant(of: find.byType(HelpBand), matching: find.byType(Text)), findsWidgets);
    await tester.shoot('simple-help-day');
  });
}

void simpleOff(DemoWorld world) {
  final settings = world.settings.settings;
  settings.value = settings.value.copyWith(hidden: const {});
}
