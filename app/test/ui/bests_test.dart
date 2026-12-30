import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/common/measure_text.dart';
import 'package:skitogether/ui/day/segment_page.dart';
import 'package:skitogether/ui/history/bests.dart';
import 'package:skitogether/ui/history/bests_page.dart';
import 'package:skitogether/ui/history/seasons.dart';
import 'package:skitogether/ui/history/session_page.dart';
import 'package:skitogether/ui/services.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

SessionSummary _day(String id, double descentM, {String? area}) => SessionSummary(
  id: id,
  name: id,
  start: demoNow,
  end: demoNow,
  areaName: area,
  stats: TrackStats(descentM: descentM),
);

Segment _run({double? max, double length = 500, double? steep, List<PisteRide> on = const []}) =>
    Segment(
      kind: SegmentKind.run,
      startIndex: 0,
      endIndex: 0,
      start: demoNow,
      end: demoNow,
      distanceM: length,
      ascentM: 0,
      descentM: 0,
      maxSpeed: max,
      maxSlopeDeg: steep,
      pistes: on,
    );

PisteRide _on(String ref, double? max, {String id = 'a'}) => PisteRide(
  pisteId: id,
  difficulty: Difficulty.intermediate,
  distanceM: 300,
  ref: ref,
  maxSpeed: max,
);

void main() {
  setUpUi();

  test('the best of each kind, wherever it was', () {
    final lift = Segment(
      kind: SegmentKind.lift,
      startIndex: 0,
      endIndex: 0,
      start: demoNow,
      end: demoNow,
      distanceM: 9000,
      ascentM: 500,
      descentM: 0,
      maxSpeed: 99,
    );
    final bests = Bests(
      [_day('one', 3000), _day('two', 5000), _day('lost', 100)],
      {
        'one': [_run(max: 20, length: 4000), lift, _run(max: 12, steep: 31)],
        'two': [lift, _run(max: 17, steep: 20)],
      },
    );
    expect(bests.mostDescent!.id, 'two');
    expect((bests.fastest!.day.id, bests.fastest!.index), ('one', 0));
    expect(bests.longest!.run.distanceM, 4000);
    expect((bests.steepest!.day.id, bests.steepest!.index), ('one', 2));
    expect(bests.pistes, isEmpty);
  });

  test('a piste counts once per run, and areas stay apart', () {
    final bests = Bests(
      [_day('one', 1, area: 'See'), _day('two', 1, area: 'See'), _day('far', 1, area: 'Ischgl')],
      {
        'one': [
          _run(
            on: [
              _on('4', 10),
              _on('7', 9),
              _on('4', 15, id: 'b'),
            ],
          ),
        ],
        'two': [
          _run(on: [_on('4', 12)]),
        ],
        'far': [
          _run(on: [_on('4', null)]),
        ],
      },
    );
    expect(
      [for (final p in bests.pistes) (p.areaName, p.piste.ref, p.count, p.maxSpeed)],
      [('See', '4', 2, 15), ('See', '7', 1, 9), ('Ischgl', '4', 1, 0)],
    );
    expect(bests.pistes.first.fastest!.day.id, 'one');
    expect(bests.pistes.last.fastest, isNull);
  });

  testWidgets('each best leads to its day, its or its run', (tester) async {
    await tester.openApp();
    await tester.tapText(S.tabHistory);
    await tester.tapText(S.bests);
    await tester.tapText(S.fastestRun);
    expect(find.byType(SegmentPage), findsOneWidget);
    await tester.pageBack();
    await tester.settle();
    await tester.tapText(S.bestDay);
    expect(find.byType(SessionPage), findsOneWidget);
    await tester.pageBack();
    await tester.settle();

    await tester.scrollTo(S.pisteNumber('24'));
    await tester.tapText(S.pisteNumber('24'));
    expect(find.byType(SegmentPage), findsOneWidget);
  });

  testWidgets('a day deleted from here no longer holds a best', (tester) async {
    final sessions = (await tester.openApp()).services.sessions;
    await tester.tapText(S.tabHistory);
    await tester.tapText(S.bests);
    String shown() => '${tester.widgetList<Stat>(find.byType(Stat)).first.measure}';
    String descent(double m) => '${tester.element(find.byType(BestsPage)).fmt.ele(m)}';

    final season = seasonOf(demoNow);
    final descents = [
      for (final d in sessions.sessions.value)
        if (seasonOf(d.start) == season) (d.stats.descentM, d.id),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    expect(shown(), descent(descents.first.$1));

    await tester.tapText(S.bestDay);
    await sessions.delete(descents.first.$2);
    await tester.pageBack();
    await tester.settle();
    expect(shown(), descent(descents[1].$1));
    expect(descents[1].$1, lessThan(descents.first.$1));
  });
}
