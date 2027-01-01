import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/clock.dart';
import 'package:skitogether/ui/help/help_page.dart';
import 'package:skitogether/ui/help/hold_button.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

Future<void> _openHelp(WidgetTester tester) async {
  await tester.tap(find.byTooltip(S.helpTitle).hitTestable());
  await tester.settle();
}

/// Holds the button for so long; with [moving] the finger scrolls instead.
Future<void> _hold(WidgetTester tester, Duration time, {double moving = 0}) async {
  await tester.ensureVisible(find.byType(HoldButton));
  await tester.settle();
  final finger = await tester.startGesture(tester.getCenter(find.byType(HoldButton)));
  await finger.moveBy(Offset(0, -moving));
  await tester.pump();
  await tester.pump(time);
  await finger.up();
  await tester.settle();
}

void main() {
  setUpUi();

  testWidgets('alone there are the numbers and the position, and nobody to call', (tester) async {
    await tester.openApp(inGroup: false, recording: false, onMap: false);
    await _openHelp(tester);
    final first = tester.getRect(find.text(S.call('112')));
    final second = tester.getRect(find.text(S.call('140')));
    expect(first.bottom, lessThan(second.top));
    expect(first.height, greaterThan(second.height));
    expect(find.text(S.helpPosition), findsOneWidget);
    expect(find.textContaining(RegExp(r'^North 47\.\d{5}°$')), findsOneWidget);
    expect(find.byType(HoldButton), findsNothing);
  });

  testWidgets('an old position does not decide whom to call', (tester) async {
    uiNow = () => demoNow.add(const Duration(hours: 2));
    await tester.openApp(inGroup: false, recording: false, onMap: false);
    await _openHelp(tester);
    expect(find.text(S.call('112')), findsOneWidget);
    expect(find.text(S.call('140')), findsNothing);
  });

  testWidgets('without anybody else in the group there are only the numbers', (tester) async {
    final world = await tester.openApp(onMap: false);
    await _openHelp(tester);
    expect(find.byType(HoldButton), findsOneWidget);
    for (final m in world.group.view.value.others) {
      await world.group.removeMember(m.id);
    }
    await tester.settle();
    expect(find.byType(HoldButton), findsNothing);
    expect(find.text(S.call('112')), findsOneWidget);
  });

  testWidgets('a server that cannot pass it on is not offered', (tester) async {
    await tester.openApp(onMap: false, prepare: (w) => w.group.canMessage = false);
    await _openHelp(tester);
    expect(find.byType(HoldButton), findsNothing);
    await tester.closeSheet();
    await tester.tapText(S.tabTogether);
    expect(find.byTooltip(S.messageTitle), findsNothing);
  });

  testWidgets('only a long press calls the friends, and it can be taken back', (tester) async {
    final world = await tester.openApp(onMap: false);
    final help = world.group.myHelp;
    await _openHelp(tester);
    await _hold(tester, const Duration(milliseconds: 700));
    expect(help.value, isNull);
    await _hold(tester, const Duration(seconds: 2), moving: 60);
    expect(help.value, isNull);
    await _hold(tester, const Duration(seconds: 2));
    expect(help.value!.place, isNotNull);

    // Sent is not yet heard.
    expect(find.text(S.helpNoAnswer), findsOneWidget);
    world.group.say('nora', MessageKind.onMyWay);
    await tester.settle();
    expect(find.text(S.helpNoAnswer), findsNothing);
    expect(find.text(S.noticeMessage('Nora', MessageKind.onMyWay)), findsOneWidget);

    // Both tabs lead back to it.
    await tester.closeSheet();
    for (final tab in [S.tabTogether, S.tabDay]) {
      await tester.tapText(tab);
      await tester.tapText(S.youCalledForHelp);
      expect(find.byType(HelpPage), findsOneWidget);
      await tester.closeSheet();
    }
    await tester.tapText(S.youCalledForHelp);
    await tester.scrollTo(S.helpOver);
    await tester.tapText(S.helpOver);
    await tester.closeSheet();
    expect(find.text(S.youCalledForHelp), findsNothing);
  });

  testWidgets('a short tap calls nobody, also with animations turned off', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final world = await tester.openApp(onMap: false);
    await _openHelp(tester);
    await _hold(tester, const Duration(milliseconds: 700));
    expect(world.group.myHelp.value, isNull);
    await _hold(tester, const Duration(seconds: 2));
    expect(world.group.myHelp.value, isNotNull);
  });

  testWidgets('a screen reader finds the band as a button of its own', (tester) async {
    final semantics = tester.ensureSemantics();
    final world = await tester.openApp(onMap: false);
    world.group.myHelp.value = MyHelp(
      at: demoNow,
      place: world.recorder.live.value.last!.geo,
      sentAt: demoNow,
    );
    await tester.settle();
    for (final tab in [S.tabDay, S.tabTogether]) {
      await tester.tapText(tab);
      final band = tester.getSemantics(find.text(S.youCalledForHelp).hitTestable());
      expect(band.label, S.youCalledForHelp);
      expect(band.rect.height, lessThan(120));
      expect(band.flagsCollection.isButton, isTrue);
    }
    semantics.dispose();
  });

  testWidgets('it says so while the call has not got through', (tester) async {
    final world = await tester.openApp(onMap: false);
    world.group.myHelp.value = MyHelp(at: demoNow, place: world.recorder.live.value.last!.geo);
    await tester.settle();
    expect(find.text(S.helpNotSent).hitTestable(), findsOneWidget);
    await tester.shoot('help-not-sent-band');
    await tester.tapText(S.youCalledForHelp);
    await tester.scrollTo(S.helpNotSentText);
    expect(find.text(S.helpNotSentText), findsOneWidget);
    expect(find.text(S.helpSent('13:24')), findsNothing);
    await tester.shoot('help-not-sent');
  });

  testWidgets('only the open app sends the call while the phone lets no service run', (
    tester,
  ) async {
    final world = await tester.openApp(onMap: false, recording: false);
    world.recorder.runs.value = false;
    world.group.myHelp.value = MyHelp(at: demoNow, place: const GeoPoint(47.1, 11.2));
    await tester.settle();
    await tester.tapText(S.youCalledForHelp);
    // The page finds a newer place and sends that; still there is no reception.
    world.group.myHelp.value = MyHelp(at: demoNow, place: const GeoPoint(47.1, 11.2));
    await tester.settle();
    await tester.scrollTo(S.helpNotSentKeepOpen);
    expect(find.text(S.helpNotSentKeepOpen), findsOneWidget);
    expect(find.text(S.helpNotSentText), findsNothing);
    await tester.shoot('help-not-sent-keep-open');

    // While the service is being started the page says neither.
    world.recorder.runs.value = null;
    await tester.settle();
    expect(find.text(S.helpNotSentKeepOpen), findsNothing);
    expect(find.text(S.helpNotSentText), findsNothing);

    // Once the service is up it goes on trying, also without a recording.
    world.recorder.runs.value = true;
    await tester.settle();
    expect(find.text(S.helpNotSentText), findsOneWidget);
    expect(find.text(S.helpNotSentKeepOpen), findsNothing);
  });

  testWidgets('a call that is sent says when friends do not see me move', (tester) async {
    final world = await tester.openApp(onMap: false);
    final help = world.group.myHelp;
    final place = world.recorder.live.value.last!.geo;
    help.value = MyHelp(at: demoNow, place: place, sentAt: demoNow);
    await tester.settle();
    await tester.tapText(S.youCalledForHelp);
    expect(find.text(S.helpNoAnswer), findsOneWidget);
    expect(find.text(S.helpMoveKeepOpen), findsNothing);

    for (final change in [
      () => world.group.setSharingPaused(true),
      world.recorder.pause,
      world.recorder.stop,
    ]) {
      await change();
      await tester.settle();
      expect(find.text(S.helpMoveKeepOpen), findsNothing);
    }
    world.recorder.runs.value = false;
    await tester.settle();
    await tester.scrollTo(S.helpMoveKeepOpen);
    await tester.shoot('help-sent-keep-open');

    help.value = MyHelp(at: demoNow, sentAt: demoNow);
    await tester.settle();
    expect(find.text(S.helpNoPlaceSent), findsOneWidget);
    expect(find.text(S.helpMoveKeepOpen), findsNothing);
    world.recorder.runs.value = true;
    await tester.settle();
    expect(find.text(S.helpNoPlaceYet), findsOneWidget);
  });

  testWidgets('a call that friends no longer see says so until it is closed', (tester) async {
    final world = await tester.openApp(onMap: false);
    await world.group.leave();
    world.group.myHelp.value = MyHelp(at: demoNow, sentAt: demoNow, lost: true);
    await tester.settle();
    await tester.shoot('help-lost-band');
    await tester.tapText(S.helpLost);
    expect(find.text(S.helpLostText), findsOneWidget);
    expect(find.text(S.helpOver), findsNothing);
    // A new position is not sent to nobody.
    expect(world.group.myHelp.value!.lost, isTrue);
    await tester.shoot('help-lost');
    await tester.scrollTo(S.close);
    await tester.tapText(S.close);
    expect(world.group.myHelp.value, isNull);
    expect(find.text(S.helpLost), findsNothing);
  });

  testWidgets('a friend who needs help comes first, and hears that I am coming', (tester) async {
    final world = await tester.openApp();
    world.group.needHelp('tobi');
    await tester.settle();
    final needs = find.text(S.friendNeedsHelp('just now')).hitTestable();
    expect(needs, findsOneWidget);
    await tester.tap(needs);
    await tester.settle();
    await tester.tapText(S.messages[MessageKind.onMyWay]!);
    expect(world.group.view.value.me!.message!.kind, MessageKind.onMyWay);
    expect(find.text(S.youAreOnYourWay).hitTestable(), findsOneWidget);
    await tester.pullUpPanel();
    expect(find.text(S.helpWhere), findsOneWidget);
    expect(find.text(S.call('140')), findsOneWidget);

    // All is well again: an ordinary friend.
    world.group.endHelpOf('tobi');
    await tester.settle();
    expect(find.text(S.helpWhere), findsNothing);
    expect(find.text(S.meetThere), findsOneWidget);
  });

  group('whom to call for a friend depends on where I am myself:', () {
    TrackPoint at(double lat, double lon, {Duration ago = Duration.zero}) =>
        TrackPoint(time: demoNow.subtract(ago), lat: lat, lon: lon, accuracy: 5);
    // Tobi is in Austria all the while.
    for (final (where, fixes, mountainRescue) in [
      ('in Austria', [at(47.08, 10.47)], true),
      ('abroad', [at(46.8, 9.83)], false),
      ('without a position', <TrackPoint>[], false),
      ('with an old position', [at(47.08, 10.47, ago: const Duration(minutes: 4))], false),
      (
        'with an old position and then a new one',
        [at(46.8, 9.83, ago: const Duration(hours: 1)), at(47.08, 10.47)],
        true,
      ),
    ]) {
      testWidgets(where, (tester) async {
        final world = await tester.openApp(
          prepare: (w) => w.recorder.place = Stream.fromIterable(fixes),
        );
        world.group.needHelp('tobi');
        await tester.settle();
        await tester.tap(find.text(S.friendNeedsHelp('just now')).hitTestable());
        await tester.settle();
        await tester.pullUpPanel();
        expect(find.text(S.call('112')), findsOneWidget);
        expect(find.text(S.call('140')), mountainRescue ? findsOneWidget : findsNothing);
      });
    }
  });

  testWidgets('the notification about my call leads to the help page', (tester) async {
    for (final before in [false, true]) {
      final world = await tester.openApp(
        onMap: false,
        prepare: (w) {
          w.group.callForHelp(null);
          if (before) w.group.showHelp.value = true;
        },
      );
      if (!before) {
        await tester.tapText(S.tabHistory);
        world.group.showHelp.value = true;
        await tester.settle();
      }
      expect(find.byType(HelpPage), findsOneWidget);
      expect(world.group.showHelp.value, isFalse);

      // Once more: still only one page.
      world.group.showHelp.value = true;
      await tester.settle();
      await tester.pageBack();
      await tester.settle();
      expect(find.byType(HelpPage), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('and nowhere once the call is over', (tester) async {
    final world = await tester.openApp(onMap: false);
    world.group.showHelp.value = true;
    await tester.settle();
    expect(find.byType(HelpPage), findsNothing);
    expect(world.group.showHelp.value, isFalse);
  });

  testWidgets('the notification about a friend leads to them', (tester) async {
    for (final before in [false, true]) {
      final world = await tester.openApp(
        onMap: false,
        prepare: (w) {
          w.group.needHelp('nora');
          if (before) w.group.showMember.value = 'nora';
        },
      );
      if (!before) {
        await _openHelp(tester);
        world.group.showMember.value = 'nora';
        await tester.settle();
      }
      expect(find.byType(HelpPage), findsNothing);
      expect(find.text(S.messages[MessageKind.onMyWay]!).hitTestable(), findsOneWidget);
      expect(world.group.showMember.value, isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('somebody who has left cannot be shown', (tester) async {
    final world = await tester.openApp(onMap: false);
    world.group.showMember.value = 'gone';
    await tester.settle();
    expect(world.group.showMember.value, isNull);
    expect(find.byTooltip(S.messageTitle).hitTestable(), findsOneWidget);
  });
}
