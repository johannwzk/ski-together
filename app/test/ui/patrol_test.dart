import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/clock.dart';
import 'package:skitogether/ui/demo/demo_patrols.dart';
import 'package:skitogether/ui/demo/demo_services.dart' show DemoWorld;
import 'package:skitogether/ui/help/help_page.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

const _see = '+43 5441 8288 22';

/// Every link that the app hands to the phone.
List<String> _watchLinks(WidgetTester tester) {
  final opened = <String>[];
  const codec = StandardMethodCodec();
  for (final name in ['plugins.flutter.io/url_launcher', 'plugins.flutter.io/url_launcher_linux']) {
    final channel = MethodChannel(name, codec);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'launch') opened.add((call.arguments as Map)['url'] as String);
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null),
    );
  }
  return opened;
}

/// The buttons are at the top of the page, what to know about the numbers is at its end.
Future<void> _toTop(WidgetTester tester) async {
  await tester.drag(find.byType(ListView).hitTestable().last, const Offset(0, 2000));
  await tester.settle();
}

Future<void> _openHelp(WidgetTester tester) async {
  await tester.tap(find.byTooltip(S.helpTitle).hitTestable());
  await tester.settle();
}

void Function(DemoWorld) _standing(double lat, double lon, {Duration ago = Duration.zero}) =>
    (w) => w.recorder.place = Stream.value(
      TrackPoint(time: demoNow.subtract(ago), lat: lat, lon: lon, accuracy: 5),
    );

void main() {
  setUpUi();

  testWidgets('112 comes first, then the ski patrol, and only a tap opens the dialler', (
    tester,
  ) async {
    final opened = _watchLinks(tester);
    await tester.openApp(inGroup: false, recording: false, onMap: false);
    await _openHelp(tester);
    final europe = tester.getRect(find.text(S.call('112')));
    final patrol = tester.getRect(find.text(_see));
    final mountains = tester.getRect(find.text(S.call('140')));
    expect(find.text(S.skiPatrol('See')), findsOneWidget);
    expect(europe.bottom, lessThan(patrol.top));
    expect(patrol.bottom, lessThan(mountains.top));
    expect(europe.height, greaterThan(patrol.height));
    await tester.shoot('patrol');

    await tester.pump(const Duration(minutes: 1));
    expect(opened, isEmpty);
    await tester.tapText(_see);
    expect(opened, ['tel:+435441828822']);
    await tester.scrollTo(S.patrolOther);
    expect(find.textContaining(S.patrolSource('January 2027')), findsOneWidget);
  });

  testWidgets('from the map it is one tap to the numbers, also without a group', (tester) async {
    await tester.openApp(inGroup: false, recording: false);
    await tester.shoot('patrol-map-alone');
    await _openHelp(tester);
    expect(find.byType(HelpPage), findsOneWidget);
    expect(find.text(_see), findsOneWidget);
  });

  testWidgets('far from every ski area there is nothing about one', (tester) async {
    await tester.openApp(onMap: false, prepare: _standing(48.14, 11.58));
    await _openHelp(tester);
    expect(find.text(S.call('112')), findsOneWidget);
    expect(find.textContaining('Ski patrol'), findsNothing);
    await tester.drag(find.byType(ListView).hitTestable().last, const Offset(0, -2000));
    await tester.settle();
    expect(find.text(S.patrolAdd), findsNothing);
  });

  testWidgets('an old position says so, and one of yesterday does not count', (tester) async {
    await tester.openApp(
      onMap: false,
      prepare: _standing(47.083, 10.465, ago: const Duration(hours: 2)),
    );
    await _openHelp(tester);
    expect(find.text(_see), findsOneWidget);
    expect(find.text(S.call('140')), findsNothing);
    expect(find.textContaining(S.patrolOld('2 h ago')), findsOneWidget);
    await tester.shoot('patrol-old');
    await tester.pumpWidget(const SizedBox());

    await tester.openApp(
      onMap: false,
      prepare: _standing(47.083, 10.465, ago: const Duration(hours: 20)),
    );
    await _openHelp(tester);
    expect(find.text(_see), findsNothing);
    expect(find.text(S.patrolOther), findsNothing);
  });

  testWidgets('where no number is known, the one on the sign is typed in once', (tester) async {
    final opened = _watchLinks(tester);
    final world = await tester.openApp(
      onMap: false,
      prepare: (w) => w.patrols = DemoPatrols()
        ..known.value = const SkiPatrolList(
          patrols: [
            SkiPatrol(id: 'See', name: 'See', points: [GeoPoint(47.063, 10.51)]),
          ],
        ),
    );
    await _openHelp(tester);
    expect(find.textContaining('Ski patrol'), findsNothing);
    await tester.scrollTo(S.patrolAdd);
    await tester.shoot('patrol-none');
    await tester.tapText(S.patrolAdd);
    final save = find.widgetWithText(FilledButton, S.save);
    expect(tester.widget<FilledButton>(save).enabled, isFalse);
    await tester.enterText(find.byType(TextField), '12');
    await tester.settle();
    expect(tester.widget<FilledButton>(save).enabled, isFalse);
    await tester.enterText(find.byType(TextField), '+43 (0)1 234 567');
    await tester.settle();
    await tester.shoot('patrol-sheet');
    await tester.tapText(S.save);
    await _toTop(tester);
    expect(find.text('+43 (0)1 234 567'), findsOneWidget);
    expect(find.text(S.skiPatrolOwn('See')), findsOneWidget);
    expect(opened, isEmpty);
    await tester.tapText('+43 (0)1 234 567');
    expect(opened, ['tel:+431234567']);

    // It can be changed, and removed.
    await tester.scrollTo(S.patrolChange);
    await tester.tapText(S.patrolChange);
    await tester.enterText(find.byType(TextField), '+43 1 999 999');
    await tester.settle();
    await tester.tapText(S.save);
    expect(world.patrols.own.value.single.number, '+43 1 999 999');
    await tester.tapText(S.patrolChange);
    await tester.tapText(S.remove);
    expect(find.text(S.patrolAdd), findsOneWidget);
    await _toTop(tester);
    expect(find.text('+43 1 999 999'), findsNothing);
  });

  testWidgets('another number on the sign comes first and keeps the built-in one', (tester) async {
    await tester.openApp(onMap: false);
    await _openHelp(tester);
    await tester.scrollTo(S.patrolOther);
    await tester.tapText(S.patrolOther);
    await tester.enterText(find.byType(TextField), '+43 1 999 999');
    await tester.settle();
    await tester.tapText(S.save);
    await _toTop(tester);
    final own = tester.getRect(find.text('+43 1 999 999'));
    expect(tester.getRect(find.text(S.call('112'))).bottom, lessThan(own.top));
    expect(own.bottom, lessThan(tester.getRect(find.text(_see)).top));
    await tester.shoot('patrol-two');
  });

  testWidgets('for a friend it is the patrol where they are, not where I am', (tester) async {
    final world = await tester.openApp(prepare: _standing(46.8, 9.83));
    world.group.needHelp('tobi');
    await tester.settle();
    await tester.tap(find.text(S.friendNeedsHelp('just now')).hitTestable());
    await tester.settle();
    await tester.pullUpPanel();
    expect(find.text(_see), findsOneWidget);
    expect(find.text(S.call('140')), findsNothing);
    expect(find.text(S.patrolOther), findsNothing);
    await tester.shoot('patrol-friend');
  });

  testWidgets('pictures of other looks', (tester) async {
    for (final (name, dark, scale, size) in [
      ('dark', true, 1.0, phone),
      ('large', false, 1.6, smallPhone),
      ('small', false, 1.0, smallPhone),
    ]) {
      await tester.openApp(onMap: false, dark: dark, textScale: scale, size: size);
      await _openHelp(tester);
      await tester.shoot('patrol-$name');
      await tester.scrollTo(S.patrolOther);
      await tester.tapText(S.patrolOther);
      await tester.shoot('patrol-sheet-$name');
      expect(tester.takeException(), isNull);
      await tester.closeSheet();
      await tester.closeSheet();
      await tester.tapText(S.tabTogether);
      await tester.shoot('patrol-map-$name');
      await tester.pumpWidget(const SizedBox());
    }
    uiNow = () => demoNow;
  });
}
