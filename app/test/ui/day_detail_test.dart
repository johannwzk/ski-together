import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/day/segment_list.dart';
import 'package:skitogether/ui/day/segment_page.dart';
import 'package:skitogether/ui/day/timeline_bar.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/history/scrub_area.dart';
import 'package:skitogether/ui/history/slider_dot.dart';
import 'package:skitogether/ui/history/track_charts.dart';
import 'package:skitogether/ui/history/track_slider.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';
import 'painted_map.dart';

final _start = DateTime(2026, 12, 29, 9);

Segment _segment(SegmentKind kind, int fromS, int toS) => Segment(
  kind: kind,
  startIndex: 0,
  endIndex: 0,
  start: _start.add(Duration(seconds: fromS)),
  end: _start.add(Duration(seconds: toS)),
  distanceM: 0,
  ascentM: 0,
  descentM: 0,
);

void main() {
  setUpUi();

  SkiMapView mapOf(WidgetTester tester) =>
      tester.widget<SkiMapView>(find.byType(SkiMapView).hitTestable());
  GeoPoint marker(WidgetTester tester) => tester.widget<SliderDot>(find.byType(SliderDot)).at;
  final slider = find.byType(TrackSlider).hitTestable();
  Offset onSlider(WidgetTester tester, double part) {
    final box = tester.getRect(find.descendant(of: slider, matching: find.byType(ScrubArea)));
    return Offset(box.left + 32 + part * (box.width - 64), box.center.dy);
  }

  Future<void> openDay(WidgetTester tester) async {
    await tester.openApp();
    await tester.tapText(S.tabHistory);
    await tester.tapText('See');
  }

  testWidgets('the slider moves the marker and the cursor of the charts', (tester) async {
    await openDay(tester);
    final cursor = tester.widget<TrackSlider>(slider).cursor;
    final before = marker(tester);
    await tester.tapAt(onSlider(tester, 0.5));
    await tester.settle();
    final half = cursor.value;
    expect(half, greaterThan(0));
    expect(distanceM(marker(tester), before), greaterThan(20));

    await tester.scrollTo(S.chartByTime);
    await tester.tapText(S.chartByTime);
    await tester.drag(find.text(S.chartByTime).hitTestable(), const Offset(0, -120));
    await tester.settle();
    final chart = find.descendant(of: find.byType(TrackCharts), matching: find.byType(ScrubArea));
    expect(tester.widget<TrackCharts>(find.byType(TrackCharts)).cursor, same(cursor));
    final box = tester.getRect(chart.first);
    await tester.dragFrom(Offset(box.center.dx, box.top + 40), Offset(box.width / 4, 0));
    await tester.settle();
    expect(cursor.value, greaterThan(half));
  });

  testWidgets('the dot is drawn above the map where the map shows its place', (tester) async {
    await openDay(tester);
    expect(mapOf(tester).scene.me, isNull);
    final dot = find.byType(SliderDot);
    final drawn = find.descendant(of: dot, matching: find.byType(DecoratedBox));
    void isInPlace() {
      final at = tester.state<PaintedMapState>(find.byType(PaintedMap)).whereIs(marker(tester));
      final seen = tester.getCenter(drawn) - tester.getTopLeft(dot);
      expect((seen - at).distance, lessThan(0.01));
    }

    isInPlace();
    final finger = await tester.startGesture(onSlider(tester, 0.3));
    await finger.moveTo(onSlider(tester, 0.5));
    await tester.pump();
    isInPlace();
    await finger.up();
    mapOf(tester).controller!.moveTo(marker(tester), minZoom: 15);
    await tester.settle();
    isInPlace();
  });

  testWidgets('the thumb does not jump, neither when touched nor when let go', (tester) async {
    await openDay(tester);
    final cursor = tester.widget<TrackSlider>(slider).cursor;
    await tester.tapAt(onSlider(tester, 0.4));
    await tester.settle();
    final at = cursor.value;
    // Touched beside its middle.
    final finger = await tester.startGesture(onSlider(tester, 0.4) + const Offset(15, 4));
    await tester.pump();
    expect(cursor.value, closeTo(at, 1));
    var t = Duration.zero;
    for (var i = 0; i < 10; i++) {
      await finger.moveBy(const Offset(8, 0), timeStamp: t += const Duration(milliseconds: 16));
    }
    final there = cursor.value;
    expect(there, greaterThan(at));
    // Held still, then the finger rolls a little while it is lifted.
    t += const Duration(milliseconds: 300);
    await finger.moveBy(const Offset(5, 1), timeStamp: t);
    await finger.moveBy(const Offset(4, 1), timeStamp: t += const Duration(milliseconds: 8));
    await finger.up(timeStamp: t += const Duration(milliseconds: 8));
    await tester.settle();
    expect(cursor.value, closeTo(there, 1));
  });

  testWidgets('a bar opens its run, others follow by bar, arrow and swipe', (tester) async {
    await openDay(tester);
    await tester.scrollTo(S.dayTimeline);
    final bar = find.byType(TimelineBar).hitTestable();
    final segments = tester.widget<TimelineBar>(bar).segments;
    final box = tester.getRect(bar);
    await tester.tapAt(Offset(box.center.dx, box.top + 30));
    await tester.settle();
    int shown() => tester.widget<TimelineBar>(find.byType(TimelineBar).hitTestable()).selected!;
    final first = shown();
    expect(first, TimelineBar.barAt(segments, box.width / 2, box.width));
    expect(find.byType(SegmentPage), findsOneWidget);

    await tester.tap(find.byTooltip(S.laterOn));
    await tester.settle();
    expect(shown(), first + 1);
    await tester.fling(find.byType(PageView), const Offset(250, 0), 1500);
    await tester.settle();
    expect(shown(), first);

    final small = tester.getRect(find.byType(TimelineBar).hitTestable());
    await tester.tapAt(Offset(small.left + 1, small.top + 30));
    await tester.settle();
    expect(shown(), 0);
    expect(find.byTooltip(S.earlier), findsOneWidget);
  });

  testWidgets('runs open while the day is being recorded', (tester) async {
    await tester.openApp();
    await tester.tapText(S.tabDay);
    await tester.scrollTo(S.dayTimeline);
    final bar = tester.getRect(find.byType(TimelineBar).hitTestable());
    await tester.tapAt(Offset(bar.left + bar.width * 0.3, bar.top + 30));
    await tester.settle();
    expect(find.byType(SegmentPage), findsOneWidget);
    expect(slider, findsOneWidget);
  });

  testWidgets('the map fills the page and goes back', (tester) async {
    await openDay(tester);
    final small = tester.getSize(find.byType(SkiMapView).hitTestable());
    await tester.tap(find.byTooltip(S.largerMap));
    await tester.settle();
    expect(
      tester.getSize(find.byType(SkiMapView).hitTestable()).height,
      greaterThan(small.height * 1.5),
    );
    expect(slider, findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.settle();
    expect(tester.getSize(find.byType(SkiMapView).hitTestable()), small);
  });

  test('a finger also reaches a very narrow bar', () {
    final day = [
      _segment(SegmentKind.run, 0, 3000),
      _segment(SegmentKind.rest, 3000, 3060),
      _segment(SegmentKind.lift, 3060, 6000),
    ];
    int at(double x) => TimelineBar.barAt(day, x, 300);
    expect([at(5), at(100), at(151), at(157), at(200), at(299)], [0, 0, 1, 1, 2, 2]);
  });

  test('a short stop at the bottom of a lift is a wait', () {
    final day = [
      _segment(SegmentKind.rest, 0, 120),
      _segment(SegmentKind.lift, 120, 600),
      _segment(SegmentKind.rest, 600, 720),
      _segment(SegmentKind.run, 720, 900),
      _segment(SegmentKind.rest, 900, 2700),
      _segment(SegmentKind.lift, 2700, 3000),
    ];
    String title(int i) => segmentTitle(day, i, demoSkiMap);
    expect([title(0), title(2), title(4)], [S.segmentWait, S.segmentRest, S.segmentRest]);
  });
}
