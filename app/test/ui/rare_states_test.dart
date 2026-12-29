import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

const _looks = [('light', false, 1.0), ('dark', true, 1.0), ('large', false, 1.3)];

/// What nobody shows in a demo, but everybody meets on a ski day.
void main() {
  setUpUi();

  for (final (look, dark, scale) in _looks) {
    Future<DemoWorld> open(
      WidgetTester t, {
      void Function(DemoWorld)? prepare,
      bool inGroup = true,
      bool recording = true,
      bool onMap = true,
      bool use24h = true,
      DateTime? now,
    }) => t.openApp(
      dark: dark,
      textScale: scale,
      prepare: prepare,
      inGroup: inGroup,
      recording: recording,
      onMap: onMap,
      use24h: use24h,
      now: now,
    );

    testWidgets('no reception for 20 minutes, $look', (t) async {
      await open(t, prepare: (w) => w.group.cutOff(const Duration(minutes: 20)));
      expect(find.text(S.offline(S.ago('20 min'))), findsOneWidget);
      await t.shoot('offline-$look');
      await t.pullUpPanel();
      expect(find.textContaining(S.ago('20 min')), findsWidgets);
      await t.shoot('offline-friends-$look');
    });

    testWidgets('no reception since yesterday, $look', (t) async {
      await open(t, recording: false, prepare: (w) => w.group.cutOff(const Duration(hours: 15)));
      await t.pullUpPanel();
      expect(find.textContaining(S.ago('15 h')), findsWidgets);
      await t.shoot('offline-night-$look');
    });

    testWidgets('no GPS in a gondola, $look', (t) async {
      final world = await open(t, prepare: (w) => w.recorder.gpsOk = false);
      expect(find.text(S.noGps), findsOneWidget);
      await t.shoot('no-gps-map-$look');
      await t.tapText(S.tabDay);
      expect(find.text(S.noGps), findsOneWidget);
      await t.shoot('no-gps-day-$look');
      world.recorder.gpsOk = true;
      world.tick();
      await t.settle();
      expect(find.text(S.noGps), findsNothing);
    });

    testWidgets('location taken away while recording, $look', (t) async {
      await open(
        t,
        onMap: false,
        prepare: (w) => w.recorder
          ..gpsOk = false
          ..issues = [RecordingIssue.locationPermission],
      );
      await t.shoot('no-permission-day-$look');
      await t.tapText(S.tabTogether);
      await t.shoot('no-permission-map-$look');
    });

    testWidgets('group ended overnight, $look', (t) async {
      final world = await open(t, recording: false);
      world.group.loseGroup(over: true);
      await t.settle();
      expect(find.text(S.groupOverTitle('See on Saturday')), findsOneWidget);
      await t.shoot('group-ended-$look');
      world.group.loseGroup(over: false);
      await t.settle();
      expect(find.text(S.lostGroupTitle('See on Saturday')), findsOneWidget);
      await t.shoot('removed-$look');
    });

    testWidgets('Start without reception, $look', (t) async {
      final world = await open(
        t,
        recording: false,
        prepare: (w) => w.group.cutOff(const Duration(minutes: 50)),
      );
      await t.tapText(S.start);
      expect(world.recorder.live.value.status, RecorderStatus.recording);
      await t.shoot('start-offline-$look');
    });

    testWidgets('first morning, $look', (t) async {
      await open(t, inGroup: false, recording: false, prepare: (w) => w.sessions.clear());
      await t.tapText(S.tabHistory);
      expect(find.text(S.historyEmptyTitle), findsOneWidget);
      await t.shoot('first-morning-$look');
    });

    testWidgets('twelve people with long names, $look', (t) async {
      await open(
        t,
        use24h: false,
        prepare: (w) {
          w.group.fillUp();
          w.group.setMeet(demoSkiMap.lifts.first.top, 'Bergrestaurant Medrigalm, Sonnenterrasse');
        },
      );
      await t.shoot('crowd-$look');
      await t.pullUpPanel();
      await t.shoot('crowd-friends-$look');
      await t.scrollTo(DemoGroup.longName);
      await t.tapText(DemoGroup.longName);
      await t.shoot('crowd-friend-$look');
      await t.tap(find.byTooltip(S.back).hitTestable().first);
      await t.settle();
      await t.tap(find.byTooltip(S.more).hitTestable().first);
      await t.settle();
      await t.shoot('crowd-group-$look');
      await t.closeSheet();
      await t.scrollTo(S.whereToMeet);
      await t.tapText(S.whereToMeet);
      await t.shoot('crowd-meet-$look');
    });
  }
}
