import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/format.dart';
import 'package:skitogether/ui/history/track_slider.dart';
import 'package:skitogether/ui/language.dart';
import 'package:skitogether/ui/map/map_hit.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

final _invite = Invite(server: Uri.parse('https://ski.example.org'), code: 'K7MQ2XHD');

void _firstStart(DemoWorld world) {
  world.settings.settings.value = const AppSettings();
  world.sessions.clear();
}

/// Opens every screen; with SHOTS set to a folder it also saves pictures.
void main() {
  setUpUi();
  for (final (suffix, dark, scale, size, speaks) in [
    ('light', false, 1.0, phone, Language.en),
    ('dark', true, 1.0, phone, Language.en),
    ('large', false, 1.3, phone, Language.de),
    ('small', false, 1.0, smallPhone, Language.fr),
  ]) {
    Future<DemoWorld> open(
      WidgetTester tester, {
      bool inGroup = true,
      bool recording = true,
      bool onMap = true,
      void Function(DemoWorld world)? prepare,
    }) => tester.openApp(
      dark: dark,
      textScale: scale,
      size: size,
      speaks: speaks,
      inGroup: inGroup,
      recording: recording,
      onMap: onMap,
      prepare: prepare,
    );

    testWidgets('three tabs, $suffix', (tester) async {
      await open(tester, onMap: false);
      await tester.shoot('day-$suffix');
      await tester.tapText(S.tabTogether);
      await tester.shoot('together-$suffix');
      await tester.tapText(S.tabDay);
      await tester.drag(find.text(S.maxSpeed).hitTestable(), const Offset(0, -700));
      await tester.settle();
      await tester.shoot('day-list-$suffix');
      await tester.tap(find.text(S.segmentRest).hitTestable().first, warnIfMissed: false);
      await tester.settle();
      await tester.shoot('segment-$suffix');
    });

    testWidgets('paused and trouble, $suffix', (tester) async {
      final world = await open(tester);
      await tester.tapText(S.pause);
      expect(find.text(S.pausedText).hitTestable(), findsOneWidget);
      await tester.shoot('paused-$suffix');
      await tester.tapText(S.tabDay);
      await tester.shoot('paused-day-$suffix');
      world.recorder.saveFailed = true;
      await tester.tapText(S.resume);
      expect(find.text(S.saveFailed).hitTestable(), findsOneWidget);
      await tester.shoot('save-failed-$suffix');
      await tester.tapText(S.tabTogether);
      await world.group.endGroup();
      await tester.settle();
      await tester.pullUpPanel();
      expect(find.text(S.lostGroupText).hitTestable(), findsOneWidget);
      await tester.shoot('group-over-$suffix');
    });

    testWidgets('group, $suffix', (tester) async {
      await open(tester);
      await tester.pullUpPanel();
      await tester.shoot('friends-$suffix');
      await tester.tap(find.byTooltip(S.inviteTitle));
      await tester.settle();
      await tester.shoot('invite-$suffix');
      await tester.closeSheet();
      await tester.tap(find.byTooltip(S.more));
      await tester.settle();
      await tester.shoot('group-$suffix');
      await tester.closeSheet();
      await tester.scrollTo(S.whereToMeet);
      await tester.tapText(S.whereToMeet);
      await tester.shoot('suggestions-$suffix');
    });

    testWidgets('admin, $suffix', (tester) async {
      final world = await open(tester, prepare: (w) => w.group.setFollower('mia'));
      Iterable<String> names() => world.group.view.value.others.map((m) => m.name);
      await tester.pullUpPanel();
      await tester.shoot('follower-$suffix');
      await tester.longPress(find.text('Tobi').hitTestable());
      await tester.settle();
      await tester.shoot('member-$suffix');
      await tester.tapText(S.makeAdmin);
      expect(world.group.view.value.others.where((m) => m.admin).single.name, 'Tobi');
      await tester.longPress(find.text('Tobi').hitTestable());
      await tester.settle();
      await tester.tapText(S.removeMember);
      await tester.shoot('remove-$suffix');
      await tester.tapText(S.remove);
      expect(names(), isNot(contains('Tobi')));
      await tester.tap(find.byTooltip(S.more));
      await tester.settle();
      await tester.shoot('group-admin-$suffix');
      await tester.tap(find.byTooltip(S.editGroup));
      await tester.settle();
      await tester.tap(find.byTooltip(S.dayLater));
      await tester.enterText(find.byType(TextField), 'See 2026');
      await tester.settle();
      await tester.shoot('edit-group-$suffix');
      await tester.tapText(S.save);
      expect(world.group.view.value.group!.name, 'See 2026');
      expect(world.group.view.value.group!.expiresAt, DateTime(2026, 12, 31, 4));
      await tester.scrollTo(S.endGroup);
      await tester.tapText(S.endGroup);
      await tester.shoot('end-group-$suffix');
      await tester.tap(find.text(S.endGroup).hitTestable().last);
      await tester.settle();
      expect(world.group.view.value.lostGroup, 'See 2026');
    });

    testWidgets('sitting out, $suffix', (tester) async {
      final world = await open(tester);
      await world.group.setMemberAway('jonas', true);
      await tester.settle();
      await tester.tap(find.byTooltip(S.more));
      await tester.settle();
      await tester.tapText(S.sitOut);
      expect(world.group.view.value.me!.away, isTrue);
      await tester.closeSheet();
      await tester.shoot('sitting-out-rest-$suffix');
      await tester.pullUpPanel();
      await tester.shoot('sitting-out-$suffix');
      await tester.scrollTo(S.whereToMeet);
      await tester.tapText(S.whereToMeet);
      await tester.tapText(S.you);
      await tester.shoot('who-comes-$suffix');
      await tester.closeSheet();
      await tester.scrollTo(S.joinInAgain);
      await tester.tapText(S.joinInAgain);
      expect(world.group.view.value.me!.away, isFalse);
    });

    testWidgets('messages, $suffix', (tester) async {
      final world = await open(tester);
      await tester.tap(find.byTooltip(S.messageTitle).hitTestable());
      await tester.settle();
      await tester.shoot('message-$suffix');
      await tester.tapText(S.messages[MessageKind.waiting]!);
      world.group.say('lena', MessageKind.comeToMe);
      await tester.settle();
      await tester.shoot('messages-rest-$suffix');
      await tester.pullUpPanel();
      await tester.shoot('messages-$suffix');
    });

    testWidgets('a friend needs help, $suffix', (tester) async {
      final world = await open(tester);
      world.group
        ..needHelp('nora')
        ..say('lena', MessageKind.onMyWay);
      await tester.settle();
      await tester.shoot('friend-help-group-$suffix');
      await tester.tap(find.text('Nora').hitTestable().first);
      await tester.settle();
      await tester.shoot('friend-help-$suffix');
      await tester.tapText(S.messages[MessageKind.onMyWay]!);
      await tester.pullUpPanel();
      await tester.shoot('friend-help-more-$suffix');
    });

    testWidgets('I need help, $suffix', (tester) async {
      final world = await open(tester, onMap: false);
      await tester.tap(find.byTooltip(S.helpTitle));
      await tester.settle();
      await tester.shoot('help-$suffix');
      await tester.drag(find.byType(ListView).hitTestable(), const Offset(0, -900));
      await tester.settle();
      await tester.shoot('help-friends-$suffix');
      await world.group.callForHelp(const GeoPoint(47.0721, 10.4419), accuracy: 6);
      world.group.say('lena', MessageKind.onMyWay);
      await tester.settle();
      await tester.drag(find.byType(ListView).hitTestable(), const Offset(0, -900));
      await tester.settle();
      await tester.shoot('help-sent-$suffix');
      await tester.closeSheet();
      await tester.shoot('help-day-$suffix');
      await tester.tapText(S.tabTogether);
      await tester.shoot('help-map-$suffix');
    });

    testWidgets('map sheets, $suffix', (tester) async {
      await open(tester);
      final view = tester.widget<SkiMapView>(find.byType(SkiMapView));
      final lift = demoSkiMap.lifts.firstWhere((l) => l.type == LiftType.gondola);
      final piste = demoSkiMap.pistes.firstWhere(
        (p) => p.ref != null && p.difficulty == Difficulty.intermediate,
      );
      view.onTap!(MapHit(lift: lift));
      await tester.settle();
      await tester.shoot('lift-$suffix');
      await tester.closeSheet();
      view.onTap!(MapHit(piste: piste, at: piste.line[piste.line.length ~/ 2]));
      await tester.settle();
      await tester.shoot('piste-$suffix');
      expect(find.textContaining(pisteTitle(piste)), findsWidgets);
      await tester.closeSheet();
      view.onLongPress!(piste.line.last, 60);
      await tester.settle();
      await tester.shoot('meet-here-$suffix');
      await tester.closeSheet();
      await tester.tap(find.byTooltip(S.layers));
      await tester.settle();
      await tester.shoot('layers-$suffix');
      await tester.scrollTo(S.fadeHarder);
      await tester.tapText(S.fadeHarder);
      await tester.scrollTo(S.difficultyColors[Difficulty.easy]!);
      await tester.tap(find.text(S.difficultyColors[Difficulty.easy]!).hitTestable().last);
      await tester.settle();
      await tester.shoot('fade-harder-$suffix');
      await tester.closeSheet();
      final shown = tester.widget<SkiMapView>(find.byType(SkiMapView)).scene;
      expect(shown.hardest, Difficulty.easy);
      await tester.shoot('faded-map-$suffix');
    });

    testWidgets('history, $suffix', (tester) async {
      await open(tester);
      await tester.tapText(S.tabHistory);
      await tester.shoot('history-$suffix');
      await tester.tapText(S.bests);
      await tester.shoot('bests-$suffix');
      await tester.closeSheet();
      await tester.settle();
      await tester.tapText('See');
      await tester.shoot('session-$suffix');
      final slider = tester.getRect(find.byType(TrackSlider));
      await tester.tapAt(Offset(slider.width * 0.47, slider.bottom - 24));
      await tester.settle();
      await tester.shoot('session-moved-$suffix');
      await tester.tap(find.byTooltip(S.replayStart));
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      await tester.shoot('replay-$suffix');
      await tester.tap(find.byTooltip(S.replayPause));
      await tester.scrollTo(S.chartTitle);
      await tester.shoot('session-chart-$suffix');
      await tester.drag(find.text(S.chartTitle).hitTestable().first, const Offset(0, -260));
      await tester.settle();
      await tester.shoot('session-runs-$suffix');
      await tester.scrollTo(S.over('100 m'));
      await tester.shoot('session-fast-$suffix');
      await tester.tapText(S.over('100 m'));
      await tester.shoot('stretch-short-$suffix');
      await tester.scrollTo(S.over('1 km'));
      await tester.tapText(S.over('1 km'));
      await tester.shoot('stretch-$suffix');
      await tester.tap(find.byTooltip(S.wholeDay));
      await tester.settle();
      final run = S.pisteNumbers(['24', '32', '30']);
      await tester.scrollTo(run);
      await tester.tapText(run);
      await tester.shoot('run-$suffix');
      await tester.scrollTo(S.runParts);
      await tester.shoot('run-parts-$suffix');
      await tester.tap(find.byTooltip(S.largerMap).hitTestable());
      await tester.settle();
      await tester.shoot('run-map-$suffix');
      await tester.tap(find.byTooltip(S.smallerMap).hitTestable());
      await tester.settle();
      await tester.closeSheet();
      await tester.scrollTo(S.segmentWait);
      await tester.shoot('session-wait-$suffix');
      await tester.tapText(S.segmentWait);
      await tester.shoot('wait-$suffix');
    });

    testWidgets('import, $suffix', (tester) async {
      final result = Completer<ImportResult>();
      var undone = false;
      final world = await open(tester);
      (world.services.sessions as DemoSessions).nextImport = GpxImport(
        progress: ValueNotifier((done: 12, total: 26)),
        result: result.future,
        undo: () async => undone = true,
      );
      await tester.tapText(S.tabHistory);
      await tester.tap(find.byTooltip(S.importDays));
      await tester.settle();
      expect(find.text(S.importProgress(12, 26)), findsOneWidget);
      await tester.shoot('import-reading-$suffix');
      final failed = ['lift ticket.pdf', for (var i = 1; i < 12; i++) 'IMG_20$i.jpg'];
      result.complete(ImportResult(imported: 23, duplicates: 3, failed: failed));
      await tester.settle();
      expect(find.text(S.importDone(ImportResult(imported: 23, duplicates: 3))), findsOneWidget);
      expect(find.textContaining(S.importUnreadable(failed)), findsOneWidget);
      await tester.shoot('import-done-$suffix');
      await tester.tapText(S.undoImport);
      expect(undone, isTrue);
      expect(find.text(S.undoImport), findsNothing);
    });

    testWidgets('settings, $suffix', (tester) async {
      await open(tester);
      await tester.tapText(S.tabDay);
      await tester.tap(find.byTooltip(S.settings).hitTestable());
      await tester.settle();
      await tester.shoot('settings-$suffix');
      await tester.scrollTo(S.howTitle);
      await tester.shoot('settings-end-$suffix');
      await tester.tapText(S.howTitle);
      await tester.shoot('how-$suffix');
    });

    testWidgets('first start alone, $suffix', (tester) async {
      final world = await open(
        tester,
        inGroup: false,
        recording: false,
        prepare: (w) {
          _firstStart(w);
          w.recorder.issues = [
            RecordingIssue.locationPermission,
            RecordingIssue.notificationPermission,
            RecordingIssue.batteryOptimization,
            RecordingIssue.backgroundLocation,
          ];
        },
      );
      await tester.shoot('welcome-$suffix');
      await tester.tapText(S.solo);
      await tester.shoot('hardest-$suffix');
      await tester.tapText(S.upToPiste(Difficulty.intermediate));
      expect(world.settings.settings.value.maxDifficulty, Difficulty.intermediate);
      await tester.shoot('prepare-$suffix');
      await tester.tapText(S.later);
      await tester.shoot('alone-$suffix');
      await tester.tapText(S.start);
      await tester.shoot('ask-location-$suffix');
      await tester.tapText(S.continueOn);
      // Turned down once, so only a quiet line reminds of the rest.
      expect(world.recorder.live.value.status, RecorderStatus.recording);
      expect(find.text(S.notAllAllowed).hitTestable(), findsOneWidget);
      await tester.shoot('may-stop-$suffix');
      await tester.tapText(S.notAllAllowed);
      await tester.shoot('keep-recording-$suffix');
      await tester.tapText(S.allow);
      expect(world.recorder.issues, isEmpty);
      expect(find.text(S.notAllAllowed), findsNothing);
      await tester.tapText(S.stop);
      await tester.shoot('stop-$suffix');
      await tester.closeSheet();
      await tester.tapText(S.tabHistory);
      await tester.shoot('history-empty-$suffix');
    });

    testWidgets('first start with friends, $suffix', (tester) async {
      await open(tester, inGroup: false, recording: false, prepare: _firstStart);
      await tester.tapText(S.withFriends);
      await tester.enterText(find.byType(TextField), 'Alex');
      await tester.settle();
      await tester.shoot('name-$suffix');
      await tester.tapText(S.createGroup);
      await tester.shoot('create-$suffix');
      await tester.tap(find.widgetWithText(FilledButton, S.createGroup).hitTestable());
      await tester.settle();
      await tester.shoot('created-$suffix');
      await tester.closeSheet();
      await tester.tapText(S.upToPiste(Difficulty.easy));
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('opened by an invite, $suffix', (tester) async {
      final world = await open(
        tester,
        inGroup: false,
        recording: false,
        prepare: (w) {
          _firstStart(w);
          w.group.pendingInvite.value = _invite;
        },
      );
      await tester.shoot('join-$suffix');
      await tester.enterText(find.byType(TextField), 'Alex');
      await tester.tapText(S.join);
      expect(world.group.view.value.inGroup, isTrue);
      await tester.tapText(S.upToPiste(Difficulty.advanced));
      expect(world.settings.settings.value.onboardingDone, isTrue);
      expect(find.byType(SkiMapView), findsOneWidget);
      await tester.shoot('joined-$suffix');
    });
  }
}
