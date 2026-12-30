import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/history/fast_ride.dart';
import 'package:skitogether/ui/history/session_page.dart';
import 'package:skitogether/ui/history/slider_dot.dart';
import 'package:skitogether/ui/history/stretch_card.dart';
import 'package:skitogether/ui/history/track_slider.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';
import 'painted_map.dart';

void main() {
  setUpUi();

  final map = find.byType(PaintedMap).hitTestable();
  final card = find.byType(StretchCard);

  Offset dot(WidgetTester tester) => tester
      .state<PaintedMapState>(map)
      .whereIs(tester.widget<SliderDot>(find.byType(SliderDot)).at);
  int colours(WidgetTester tester) => {
    for (final t in tester.widget<SkiMapView>(find.byType(SkiMapView).hitTestable()).scene.track)
      t.color,
  }.length;

  Future<void> tapRow(WidgetTester tester, String title) async {
    final row = find.descendant(of: find.byType(FastRide), matching: find.text(title));
    await tester.scrollTo(title);
    await tester.ensureVisible(row);
    await tester.settle();
    await tester.tap(row);
    await tester.settle();
  }

  testWidgets('a tap on a fast stretch shows it on the map, another one the day', (tester) async {
    await tester.openApp();
    await tester.tapText(S.tabHistory);
    await tester.tapText('See');
    final whole = tester.state<PaintedMapState>(map).metersPerPixel;

    await tapRow(tester, S.over('500 m'));
    expect(card, findsOneWidget);
    expect(find.descendant(of: card, matching: find.textContaining(S.over('500 m'))), findsOne);
    expect(tester.state<PaintedMapState>(map).metersPerPixel, lessThan(whole / 2));
    expect((Offset.zero & tester.getSize(map)).contains(dot(tester)), isTrue);
    final cursor = tester.widget<TrackSlider>(find.byType(TrackSlider)).cursor;
    expect(cursor.value, greaterThan(0));

    await tapRow(tester, S.over('500 m'));
    expect(card, findsNothing);
    expect(tester.state<PaintedMapState>(map).metersPerPixel, whole);
    expect(colours(tester), greaterThan(2));

    await tapRow(tester, S.over('100 m'));
    await tapRow(tester, S.over('1 km'));
    expect(find.descendant(of: card, matching: find.textContaining(S.over('1 km'))), findsOne);
    await tester.tap(find.byTooltip(S.wholeDay));
    await tester.settle();
    expect(card, findsNothing);

    await tapRow(tester, S.over('1 km'));
    await tester.binding.handlePopRoute();
    await tester.settle();
    expect(card, findsNothing);
    expect(find.byType(SessionPage), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.settle();
    expect(find.byType(SessionPage), findsNothing);
  });

  testWidgets('the fastest run of the season opens its day at the top speed', (tester) async {
    await tester.openApp();
    await tester.tapText(S.tabHistory);
    await tester.tapText(S.bests);
    await tester.tapText(S.fastestRun);
    expect(find.byType(SessionPage), findsOneWidget);
    expect(find.descendant(of: card, matching: find.textContaining(S.maxSpeed)), findsOne);
    final moment = tester.widget<TrackSlider>(find.byType(TrackSlider));
    final at = moment.day.profile.at(moment.cursor.value), shown = moment.day.segments;
    final top = [
      for (final s in shown)
        if (s.kind == SegmentKind.run) s.maxSpeed ?? 0.0,
    ];
    expect(at.speed, closeTo(top.reduce((a, b) => a > b ? a : b), 1));

    // It began here, so "back" leaves it.
    await tester.binding.handlePopRoute();
    await tester.settle();
    expect(find.byType(SessionPage), findsNothing);
  });
}
