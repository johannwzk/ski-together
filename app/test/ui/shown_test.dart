import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/common/scale_legend.dart';
import 'package:skitogether/ui/day/dashboard.dart';
import 'package:skitogether/ui/day/timeline_bar.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/format.dart';
import 'package:skitogether/ui/history/bests_page.dart';
import 'package:skitogether/ui/history/numbers.dart';
import 'package:skitogether/ui/history/session_page.dart';
import 'package:skitogether/ui/history/track_charts.dart';
import 'package:skitogether/ui/settings/shown_page.dart';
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

  void Function(DemoWorld) hide(Set<ShownPart> parts, {bool percent = false}) => (world) {
    final settings = world.settings.settings;
    settings.value = settings.value.copyWith(hidden: parts, slopeInPercent: percent);
  };

  Set<ShownPart> hidden(DemoWorld world) => world.settings.settings.value.hidden;

  Finder number(String label) =>
      find.descendant(of: find.byType(Dashboard), matching: find.text(label));

  for (final (look, dark, scale, size) in _looks) {
    testWidgets('a long press hides a number, and it comes back, $look', (tester) async {
      final world = await tester.openApp(dark: dark, textScale: scale, size: size, onMap: false);
      expect(number(S.steepness), findsOneWidget);
      await tester.longPress(number(S.steepness));
      await tester.settle();
      await tester.shoot('shown-menu-$look');
      await tester.tapText(S.hidePart(S.steepness));
      expect(hidden(world), {ShownPart.steepness});
      expect(number(S.steepness), findsNothing);
      await tester.shoot('shown-hidden-$look');
      await tester.tapText(S.undo);
      expect(hidden(world), isEmpty);
      expect(number(S.steepness), findsOneWidget);
    });

    testWidgets('everything can be chosen on one page, $look', (tester) async {
      final world = await tester.openApp(dark: dark, textScale: scale, size: size, onMap: false);
      await tester.longPress(number(S.speed));
      await tester.settle();
      await tester.tapText(S.chooseShown);
      expect(find.byType(ShownPage), findsOneWidget);
      await tester.shoot('shown-page-$look');
      final page = find.byType(ShownPage);
      for (final part in ShownPart.values) {
        final row = find.descendant(
          of: page,
          matching: find.widgetWithText(SwitchListTile, S.shownParts[part]!),
        );
        await tester.scrollUntilVisible(
          row,
          200,
          scrollable: find.descendant(of: page, matching: find.byType(Scrollable)).first,
        );
        await tester.ensureVisible(row);
        await tester.settle();
        await tester.tap(row);
        await tester.settle();
      }
      expect(hidden(world), ShownPart.values.toSet());
      await tester.shoot('shown-page-nothing-$look');
      await tester.tapText(S.done);
      expect(find.byType(Dashboard), findsNothing);
      expect(find.text(S.chooseShown).hitTestable(), findsOneWidget, reason: 'the way back');
    });
  }

  testWidgets('hidden numbers leave no holes', (tester) async {
    await tester.openApp(
      onMap: false,
      prepare: hide({ShownPart.speed, ShownPart.descent, ShownPart.altitude, ShownPart.timeline}),
    );
    expect(number(S.speed), findsNothing);
    expect(number(S.altitude), findsNothing);
    expect(find.byType(TimelineBar), findsNothing);
    final distance = tester.getRect(number(S.skiDistance)),
        steep = tester.getRect(number(S.steepness));
    expect(distance.top, steep.top, reason: 'side by side');
    await tester.shoot('shown-three');
  });

  testWidgets('the numbers above the map are hidden there', (tester) async {
    final world = await tester.openApp();
    expect(find.byType(QuickStats), findsOneWidget);
    await tester.longPress(find.text(S.altitude).hitTestable());
    await tester.settle();
    await tester.tapText(S.hidePart(S.shownOnMap));
    expect(hidden(world), {ShownPart.onMap});
    for (var i = 0; i < 400 && world.recorder.live.value.liftTopAt != null; i++) {
      world.tick(10);
    }
    await tester.settle();
    expect(find.byType(QuickStats), findsNothing);
    world.recorder.gpsOk = false;
    await tester.settle();
    expect(find.text(S.noGps).hitTestable(), findsOneWidget, reason: 'warnings stay');
  });

  testWidgets('no position is said although the speed is hidden', (tester) async {
    final world = await tester.openApp(prepare: hide({ShownPart.speed}));
    expect(find.text(S.altitude).hitTestable(), findsOneWidget);
    world.recorder.gpsOk = false;
    await tester.settle();
    expect(find.text(S.noGps).hitTestable(), findsOneWidget);
  });

  testWidgets('the same is hidden in a day', (tester) async {
    await tester.openApp(
      recording: false,
      onMap: false,
      prepare: hide({ShownPart.speed, ShownPart.charts, ShownPart.bests}),
    );
    await tester.tapText(S.tabHistory);
    expect(find.byType(BestsTile), findsNothing);
    await tester.shoot('shown-history');
    await tester.scrollTo('Fresh snow');
    await tester.tapText('Fresh snow');
    Finder inside(Finder what) =>
        find.descendant(of: find.byType(SessionPage), matching: what, skipOffstage: false);
    expect(inside(find.byType(Numbers)), findsOneWidget);
    expect(inside(find.text(S.maxSpeed)), findsNothing);
    expect(inside(find.byType(TrackCharts)), findsNothing);
    expect(inside(find.text(S.colorBySpeed)), findsNothing, reason: 'only one left to choose');
    await tester.shoot('shown-session');
  });

  testWidgets('steepness in percent, everywhere', (tester) async {
    final world = await tester.openApp(recording: false, onMap: false);
    await tester.tap(find.byTooltip(S.settings).hitTestable());
    await tester.settle();
    await tester.scrollTo(S.slopeInPercent);
    await tester.tapText(S.slopeInPercent);
    await tester.shoot('percent-settings');
    expect(world.settings.settings.value.slopeInPercent, isTrue);
    await tester.scrollTo(S.joinShortBreaks);
    await tester.tapText(S.joinShortBreaks);
    expect(world.settings.settings.value.joinShortBreaks, isTrue);
    expect(
      find.descendant(of: find.byType(ScaleLegend), matching: find.textContaining('°')),
      findsNothing,
    );
    await tester.tapText(S.done);
    await tester.tapText(S.tabHistory);
    await tester.scrollTo('Fresh snow');
    await tester.tapText('Fresh snow');
    await tester.tapText(S.colorBySteepness);
    await tester.shoot('percent-session');
    expect(
      find.descendant(
        of: find.byType(SessionPage),
        matching: find.textContaining('°'),
        skipOffstage: false,
      ),
      findsNothing,
    );
  });

  test('percent and degrees', () {
    const deg = Fmt(Units.metric), percent = Fmt(Units.metric, slopeInPercent: true);
    expect('${deg.slope(45)}', '45°');
    expect('${percent.slope(45)}', '100%');
    expect('${percent.slope(-16.7)}', '30%');
    expect('${percent.slope(null)}', '${deg.slope(null)}');
    expect('${percent.otherSlope(45)}', '45°');
    expect(percent.slopeDeg(100), closeTo(45, 1e-9));
  });
}
