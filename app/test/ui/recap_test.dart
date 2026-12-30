import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/format.dart';
import 'package:skitogether/ui/history/recap/recap_picture.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

void main() {
  setUpUi();

  /// A lift of 600 m height and the run down beside it.
  const lift = Lift(
    id: 'l',
    type: LiftType.chairLift,
    line: [GeoPoint(47, 10, 1800), GeoPoint(47.012, 10, 2400)],
  );
  final map = SkiMap(
    areas: const [],
    lifts: const [lift],
    pistes: const [
      Piste(
        id: 'p',
        difficulty: Difficulty.easy,
        line: [GeoPoint(47.012, 10.001, 2400), GeoPoint(47, 10.001, 1800)],
      ),
    ],
  );

  /// Drives there from home, skis once, and drives home, which looks like a run.
  SessionDetail day({String name = '2026-12-28', String? area = 'See'}) {
    final start = DateTime(2026, 12, 28, 9);
    final ways = [
      (SegmentKind.run, const GeoPoint(47.3, 10.3, 1900), const GeoPoint(47.05, 10.05, 1000)),
      (SegmentKind.rest, const GeoPoint(47.05, 10.05, 1000), const GeoPoint(47, 10, 1800)),
      (SegmentKind.lift, const GeoPoint(47, 10, 1800), const GeoPoint(47.012, 10, 2400)),
      (SegmentKind.run, const GeoPoint(47.012, 10.001, 2400), const GeoPoint(47, 10.001, 1800)),
      (SegmentKind.run, const GeoPoint(47, 10.001, 1800), const GeoPoint(47.3, 10.3, 800)),
    ];
    final points = <TrackPoint>[];
    final segments = <Segment>[];
    for (final (kind, a, b) in ways) {
      final first = points.length;
      for (var i = 0; i <= 200; i++) {
        double mix(double x, double y) => x + (y - x) * i / 200;
        points.add(
          TrackPoint(
            time: start.add(Duration(seconds: points.length)),
            lat: mix(a.lat, b.lat),
            lon: mix(a.lon, b.lon),
            ele: mix(a.ele!, b.ele!),
          ),
        );
      }
      segments.add(
        Segment(
          kind: kind,
          startIndex: first,
          endIndex: points.length - 1,
          start: points[first].time,
          end: points.last.time,
          distanceM: 1300,
          ascentM: 0,
          descentM: 600,
        ),
      );
    }
    return SessionDetail(
      summary: SessionSummary(
        id: 'd',
        name: name,
        start: start,
        end: points.last.time,
        stats: computeStats(points, segments),
        areaName: area,
      ),
      points: points,
      segments: segments,
    );
  }

  test('only the skiing gets into the picture', () {
    final lines = skiLines(day(), map);
    expect(lines.lifts, hasLength(1));
    for (final p in [...lines.lifts, ...lines.runs].expand((l) => l)) {
      expect(distanceM(p, const GeoPoint(47.006, 10)), lessThan(1500));
    }
    expect(lineLengthM(lines.runs.first), closeTo(1330, 60));
  });

  test('without a ski map the way there is left out, too', () {
    final lines = skiLines(day(), SkiMap.empty());
    expect(lines.runs, hasLength(2), reason: 'what follows the first lift');
  });

  testWidgets('any name and any numbers fit', (tester) async {
    for (final (i, (name, area)) in const [
      ('2026-12-28', 'See'),
      ('A very long name of a day that nobody would ever write', 'Saint-Martin-de-Belleville'),
      ('2026-12-28', null),
    ].indexed) {
      final one = day(name: name, area: area);
      final picture = RecapPicture(
        day: one.summary,
        map: map,
        lines: skiLines(one, map),
        fmt: const Fmt(Units.imperial),
      );
      final png = (await tester.runAsync(picture.png))!;
      final size = ByteData.sublistView(png, 16, 24);
      expect((size.getUint32(0), size.getUint32(4)), (1080, 1350));
      if (shotDir != null) File('$shotDir/recap-odd-$i.png').writeAsBytesSync(png);
    }
  });

  for (final dark in [false, true]) {
    final suffix = dark ? 'dark' : 'light';
    testWidgets('shows the picture of a day and sends it, $suffix', (tester) async {
      final sent = <Object?>[];
      final folder = Directory.systemTemp.createTempSync();
      addTearDown(() => folder.deleteSync(recursive: true));
      final channels = tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => folder.path,
        )
        ..setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/share'), (
          call,
        ) async {
          sent.add(call.arguments);
          return 'com.whatsapp';
        });
      await tester.openApp(dark: dark, recording: false);
      await tester.tapText(S.tabHistory);
      await tester.tapText('Fresh snow');
      await tester.tap(find.byTooltip(S.shareDay));
      await tester.settle();
      await tester.shoot('share-day-$suffix');
      final painted = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((w) => w.painter)
          .whereType<RecapPicture>()
          .single;
      if (shotDir != null && !dark) {
        final png = (await tester.runAsync(painted.png))!;
        File('$shotDir/recap.png').writeAsBytesSync(png);
      }
      await tester.runAsync(() async {
        await tester.tap(find.text(S.sharePicture));
        for (var i = 0; i < 50 && sent.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          await tester.pump();
        }
      });
      await tester.settle();
      expect('${sent.single}', contains('ski-together.png'));
      expect(find.text(S.sharePicture), findsNothing, reason: 'closes when it is sent');
      channels
        ..setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), null)
        ..setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/share'), null);
    });
  }
}
