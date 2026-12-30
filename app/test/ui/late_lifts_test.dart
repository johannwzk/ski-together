import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/common/sheets.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/route/route_watch.dart';
import 'package:skitogether/ui/route/way_page.dart';
import 'package:skitogether/ui/route/way_view.dart';
import 'package:skitogether/ui/shell.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/meet_here_sheet.dart';
import 'package:skitogether/ui/together/panel.dart';
import 'package:skitogether/ui/together/place_sheet.dart';
import 'package:skitogether/ui/together/suggested_place.dart';

import 'harness.dart';

void main() {
  setUpUi();

  Future<void> show(
    WidgetTester tester, {
    required int hour,
    required int needLift,
    bool dark = false,
    double scale = 1,
  }) async {
    final now = DateTime(2026, 12, 29, hour, 10);
    final world = await tester.openApp(now: now, dark: dark, textScale: scale);
    final view = world.group.view.value;
    final ids = [for (final m in view.others.take(3)) m.id];
    final place = MeetSuggestion(
      label: 'Medrigalm',
      place: const GeoPoint(47.07375, 10.47709),
      arrivalSeconds: {for (final id in ids) id: 420},
      waitSeconds: 0,
      needsLift: ids.take(needLift).toSet(),
    );
    showSkiSheet<void>(
      tester.element(find.byType(Shell)),
      (_) => SuggestedPlace(suggestion: place, view: view, best: true, onPressed: () async {}),
    );
    await tester.settle();
  }

  final hint = find.textContaining('may already be closed');

  testWidgets('at noon nobody hears about closing lifts', (tester) async {
    await show(tester, hour: 13, needLift: 1);
    expect(find.text('Medrigalm'), findsOneWidget);
    expect(hint, findsNothing);
  });

  testWidgets('nor late in the day without a lift on the way', (tester) async {
    await show(tester, hour: 15, needLift: 0);
    expect(hint, findsNothing);
  });

  testWidgets('several people share one line', (tester) async {
    await show(tester, hour: 15, needLift: 2);
    expect(find.text(S.meetNeedLift), findsOneWidget);
  });

  testWidgets('says nothing about somebody who has left the group', (tester) async {
    final world = await tester.openApp(now: DateTime(2026, 12, 29, 15, 10));
    const place = MeetSuggestion(
      label: 'Medrigalm',
      place: GeoPoint(47.07375, 10.47709),
      arrivalSeconds: {'gone': 420},
      waitSeconds: 0,
      needsLift: {'gone'},
      aboveLimitM: {
        'gone': {Difficulty.advanced: 800},
      },
    );
    showSkiSheet<void>(
      tester.element(find.byType(Shell)),
      (_) => SuggestedPlace(
        suggestion: place,
        view: world.group.view.value,
        best: true,
        onPressed: () async {},
      ),
    );
    await tester.settle();
    expect(tester.takeException(), isNull);
    expect(find.text('Medrigalm'), findsOneWidget);
    expect(hint, findsNothing);
    expect(find.textContaining('800'), findsNothing);
  });

  for (final (suffix, dark, scale) in [
    ('light', false, 1.0),
    ('dark', true, 1.0),
    ('large', false, 1.3),
  ]) {
    testWidgets('late in the day a lift may be closed, $suffix', (tester) async {
      await show(tester, hour: 15, needLift: 1, dark: dark, scale: scale);
      expect(hint, findsOneWidget);
      await tester.shoot('suggestion-late-$suffix');
    });
  }

  // Up the last lift of the valley: everybody needs one on the way there.
  final top = demoSkiMap.lifts.firstWhere((l) => l.name == 'Versingbahn').top;
  final hut = SkiPlace(id: 'hut', kind: PlaceKind.hut, name: 'Hut', point: top);

  for (final (hour, says) in [(13, findsNothing), (16, findsOneWidget)]) {
    Future<BuildContext> open(WidgetTester tester, {bool inGroup = true}) async {
      await tester.openApp(now: DateTime(2026, 12, 29, hour, 30), inGroup: inGroup);
      return tester.element(find.byType(TogetherPanel));
    }

    testWidgets('on the way to a place at $hour:30', (tester) async {
      final context = await open(tester);
      unawaited(WayPage.open(context, RouteScope.of(context, listen: false), WayGoal.place(hut)));
      await tester.settle();
      expect(find.byType(WayLegs), findsOneWidget);
      expect(hint, says);
      await tester.shoot('way-late-$hour');
    });

    testWidgets('at "Meet at this place?" at $hour:30', (tester) async {
      final context = await open(tester);
      showSkiSheet<void>(context, (_) => MeetHereSheet(at: top, me: null));
      await tester.settle();
      expect(hint, says);
      await tester.shoot('meet-here-late-$hour');
    });

    testWidgets('at a hut, alone, at $hour:30', (tester) async {
      final context = await open(tester, inGroup: false);
      showSkiSheet<void>(
        context,
        (_) => PlaceSheet(place: hut, me: demoSkiMap.lifts.first.bottom, onRoute: () {}),
      );
      await tester.settle();
      expect(hint, says);
    });
  }
}
