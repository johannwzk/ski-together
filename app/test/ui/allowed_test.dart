import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/recording/issue_banner.dart';
import 'package:skitogether/ui/recording/prepare_sheet.dart';
import 'package:skitogether/ui/recording/record_controls.dart';
import 'package:skitogether/ui/route/route_strings.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/suggestions_sheet.dart';

import 'harness.dart';

const _all = [
  RecordingIssue.locationPermission,
  RecordingIssue.notificationPermission,
  RecordingIssue.batteryOptimization,
  RecordingIssue.backgroundLocation,
];

/// What the phone allows, and what somebody likes to ski: asked once, visible
/// while it matters, never in the way.
void main() {
  setUpUi();

  void neverAsked(DemoWorld world) =>
      world.settings.settings.value = world.settings.settings.value.copyWith(pisteAsked: false);

  bool asked(DemoWorld world) => world.settings.settings.value.pisteAsked;

  Finder banner(String title) =>
      find.descendant(of: find.byType(IssueBanner), matching: find.text(title)).hitTestable();

  /// As if somebody had been in the phone's settings.
  Future<void> comeBack(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.settle();
  }

  group('the hardest piste', () {
    testWidgets('is asked once, before the first search for a meeting place', (tester) async {
      final world = await tester.openApp(recording: false, prepare: neverAsked);
      expect(find.text(S.askHardest), findsNothing);
      await tester.tapText(S.whereToMeet);
      expect(find.text(S.askHardest), findsOneWidget);
      await tester.tapText(S.upToPiste(Difficulty.easy));
      expect(world.settings.settings.value.maxDifficulty, Difficulty.easy);
      expect(find.byType(SuggestionsSheet), findsOneWidget);
      await tester.closeSheet();
      await tester.tapText(S.whereToMeet);
      expect(find.text(S.askHardest), findsNothing);
    });

    testWidgets('is asked before the first route; swiped away is an answer too', (tester) async {
      final world = await tester.openApp(
        recording: false,
        prepare: (w) {
          neverAsked(w);
          w.recorder.place = const Stream.empty();
        },
      );
      await tester.pullUpPanel();
      await tester.scrollTo(RouteS.plan);
      await tester.tapText(RouteS.plan);
      expect(find.text(S.askHardest), findsOneWidget);
      await tester.closeSheet();
      expect(find.text(RouteS.tapStart), findsOneWidget);
      expect(asked(world), isTrue);
      expect(world.settings.settings.value.maxDifficulty, const AppSettings().maxDifficulty);
    });

    testWidgets('is not asked on the slopes', (tester) async {
      final world = await tester.openApp(prepare: neverAsked);
      await tester.tapText(S.whereToMeet);
      expect(find.byType(SuggestionsSheet), findsOneWidget);
      expect(find.text(S.askHardest), findsNothing);
      expect(asked(world), isFalse);
    });
  });

  testWidgets('a screen reader finds Start beside what is not allowed', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.openApp(recording: false, prepare: (w) => w.recorder.issues = [..._all]);
    await tester.tapText(S.tabDay);
    expect(find.text(S.fix).hitTestable(), findsOneWidget);
    expect(find.bySemanticsLabel(S.start).hitTestable(), findsOneWidget);
    semantics.dispose();
  });

  group('the list', () {
    Future<DemoWorld> openList(WidgetTester tester) async {
      final world = await tester.openApp(
        recording: false,
        prepare: (w) => w.recorder.issues = [..._all],
      );
      await tester.tapText(S.fix);
      expect(find.byType(PrepareSheet), findsOneWidget);
      return world;
    }

    Finder points(IconData icon) =>
        find.descendant(of: find.byType(PrepareSheet), matching: find.byIcon(icon));

    testWidgets('has points that turn into ticks, also when allowed in the settings', (
      tester,
    ) async {
      final world = await openList(tester);
      expect(points(Icons.circle), findsNWidgets(4));
      expect(points(Icons.check_rounded), findsNothing);
      world.recorder.issues = [..._all]..remove(RecordingIssue.batteryOptimization);
      await comeBack(tester);
      expect(points(Icons.circle), findsNWidgets(3));
      expect(points(Icons.check_rounded), findsOneWidget);
      await tester.shoot('list-ticks');
      world.recorder.issues = [];
      await comeBack(tester);
      expect(points(Icons.check_rounded), findsNWidgets(4));
      await tester.tapText(S.done);
      expect(find.byType(PrepareSheet), findsNothing);
      expect(find.byType(FilledButton).hitTestable(), findsNothing);
    });

    testWidgets('is through after one button', (tester) async {
      final world = await openList(tester);
      await tester.tapText(S.allow);
      expect(world.recorder.issues, isEmpty);
      expect(find.byType(PrepareSheet), findsNothing);
      expect(world.settings.settings.value.refused, isEmpty);
    });
  });

  for (final issue in RecordingIssue.values) {
    for (final recording in [false, true]) {
      testWidgets('${issue.name} missing, ${recording ? 'recording' : 'before Start'}', (
        tester,
      ) async {
        final world = await tester.openApp(
          recording: recording,
          prepare: (w) => w.recorder.issues = [issue],
        );
        for (final tab in [S.tabTogether, S.tabDay]) {
          await tester.tapText(tab);
          expect(banner(S.issueTitles[issue]!), findsOneWidget);
          expect(banner(S.issueTexts[issue]!), findsOneWidget);
        }
        await tester.shoot('banner-${issue.name}-${recording ? 'recording' : 'idle'}');
        await tester.tapText(S.fix);
        expect(find.byType(PrepareSheet), findsNothing);
        expect(world.recorder.issues, isEmpty);
        expect(banner(S.issueTitles[issue]!), findsNothing);
      });
    }
  }

  testWidgets('several share one banner, which "Later" makes small for good', (tester) async {
    final world = await tester.openApp(
      recording: false,
      prepare: (w) => w.recorder.issues = [..._all],
    );
    expect(banner(S.notAllAllowed), findsOneWidget);
    await tester.shoot('banner-several');
    await tester.tapText(S.later);
    expect(banner(S.notAllAllowed), findsOneWidget);
    expect(banner(S.fix), findsNothing);
    await tester.shoot('banner-small');
    expect(world.settings.settings.value.refused, {..._all});

    // One is allowed after all and taken away again: worth a clear word.
    world.recorder.issues = [..._all]..remove(RecordingIssue.batteryOptimization);
    await comeBack(tester);
    expect(banner(S.fix), findsNothing);
    world.recorder.issues = [..._all];
    await comeBack(tester);
    expect(banner(S.fix), findsOneWidget);

    world.recorder.issues = [];
    await comeBack(tester);
    expect(banner(S.notAllAllowed), findsNothing);
  });

  testWidgets('a recording without location stays loud, whatever was turned down', (tester) async {
    await tester.openApp(
      prepare: (w) {
        w.recorder.issues = [RecordingIssue.locationServiceOff];
        w.settings.settings.value = w.settings.settings.value.copyWith(
          refused: {RecordingIssue.locationServiceOff},
        );
      },
    );
    expect(banner(S.fix), findsOneWidget);
    expect(banner(S.later), findsNothing);
    expect(find.byType(BigButton).hitTestable(), findsWidgets);
  });
}
