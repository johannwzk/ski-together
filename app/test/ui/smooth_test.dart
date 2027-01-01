import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/clock.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/map/map_people.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/friend_panel.dart';

import 'harness.dart';
import 'painted_map.dart';

/// Friends are shown where they probably are, and go there without jumps.
void main() {
  setUpUi();

  late DemoWorld world;
  PaintedMapState map(WidgetTester tester) =>
      tester.state<PaintedMapState>(find.byType(PaintedMap, skipOffstage: false));
  MapPerson lena(WidgetTester tester) =>
      map(tester).markers.single
          .followedBy(map(tester).markers.standOut)
          .firstWhere((p) => p.id == 'lena');
  GeoPoint told() => world.group.view.value.others.firstWhere((m) => m.id == 'lena').position!.geo;

  Future<void> open(WidgetTester tester, {bool dark = false, double textScale = 1}) async {
    world = await tester.openApp(inGroup: true, dark: dark, textScale: textScale);
    uiNow = () => world.now;
    map(tester).moveTo(told(), 14.6);
    await tester.settle();
  }

  testWidgets('a new position is reached in small steps', (tester) async {
    await open(tester);
    final before = lena(tester).at;
    world.tick(10);
    await tester.pump();
    expect(distanceM(lena(tester).at, before), lessThan(1), reason: 'no jump');
    var last = before;
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 80));
      final at = lena(tester).at;
      expect(distanceM(last, at), lessThan(20));
      last = at;
    }
    expect(distanceM(last, told()), lessThan(15));
    expect(distanceM(last, before), greaterThan(20));
  });

  testWidgets('without news they ride on all the same', (tester) async {
    await open(tester);
    world.group.silence('lena');
    final from = told();
    world.tick(60);
    await tester.settle();
    expect(distanceM(lena(tester).at, from), greaterThan(100));
    expect(lena(tester).guessed, isFalse);
    expect(lena(tester).trail, isEmpty);
  });

  testWidgets('nobody is moved while nobody looks', (tester) async {
    await open(tester);
    await tester.tapText(S.tabHistory);
    await tester.settle();
    final before = lena(tester).at;
    world.tick(10);
    await tester.pump(const Duration(seconds: 3));
    await tester.tapText(S.tabTogether);
    await tester.pump();
    await tester.pump();
    expect(lena(tester).at, isNot(before));
    expect(distanceM(lena(tester).at, told()), lessThan(15), reason: 'at once');
  });

  for (final (dark, textScale) in [(false, 1.0), (true, 1.0), (false, 1.6)]) {
    testWidgets('a guess looks like one, dark: $dark, text: $textScale', (tester) async {
      await open(tester, dark: dark, textScale: textScale);
      final look = '${dark ? '_dark' : ''}${textScale > 1 ? '_large' : ''}';
      world.group.silence('lena');
      final from = told();
      world.tick(150);
      map(tester).moveTo(from, 14);
      await tester.settle();
      final guess = lena(tester);
      expect(guess.guessed, isTrue);
      expect(guess.trail.first, from);
      expect(guess.trail.last, guess.at);
      expect(guess.seen, '2 min ago');
      expect(guess.note, isNull);
      map(tester).moveTo(guess.at, 14);
      await tester.settle();
      await tester.shoot('guess$look');
      await tester.tapAt(
        tester.getTopLeft(find.byType(PaintedMap)) + map(tester).whereIs(guess.at),
      );
      await tester.settle();
      expect(find.byType(FriendPanel), findsOneWidget);
      expect(lena(tester).watched, isTrue);
      await tester.shoot('guess_followed$look');

      // In the end nothing can be said any more.
      world.tick(3600);
      await tester.settle();
      expect(lena(tester).at, from);
      expect((lena(tester).old, lena(tester).guessed), (true, false));
      expect(lena(tester).trail, isEmpty);
      await tester.shoot('guess_over$look');
    });
  }
}
