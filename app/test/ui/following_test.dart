import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/map/map_hit.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/route/route_strings.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/panel.dart';
import 'package:skitogether/ui/together/search_page.dart';

import 'harness.dart';
import 'painted_map.dart';

/// While recording the map goes along with me, but never against somebody's hand.
void main() {
  setUpUi();

  late DemoWorld world;
  late PaintedMapState map;

  /// The part of the map that nothing covers.
  late Rect free;

  GeoPoint here() => world.recorder.live.value.last!.geo;
  bool seesMe() => free.contains(map.whereIs(here()));

  Future<void> open(WidgetTester tester, {bool recording = true}) async {
    world = await tester.openApp(recording: recording);
    map = tester.state<PaintedMapState>(find.byType(PaintedMap));
    final panel = find.descendant(
      of: find.byType(TogetherPanel),
      matching: find.byType(CustomScrollView),
    );
    free = Rect.fromLTRB(0, 116, phone.width - 70, tester.getTopLeft(panel).dy);
  }

  /// Where there is nothing to tap, below the button for help.
  Offset nothing() => [
    for (var y = free.top + 70; y < free.bottom - 10; y += 20)
      for (var x = free.left + 10; x < free.right - 10; x += 20) Offset(x, y),
  ].firstWhere((at) => map.hitAt(at) == null);

  /// So close that a run leaves the map again and again.
  void lookClosely() => map.moveTo(here(), 15.5);

  Future<void> ski(WidgetTester tester) async {
    world.tick(20);
    await tester.settle();
  }

  Future<void> expectAlong(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await ski(tester);
      expect(seesMe(), isTrue, reason: 'after ${(i + 1) * 20} s');
    }
  }

  /// Ten minutes on the way, without the map moving once.
  Future<void> expectStill(WidgetTester tester) async {
    final (top, bottom) = (demoSkiMap.lifts.first.top, demoSkiMap.lifts.first.bottom);
    final before = (map.whereIs(top), map.whereIs(bottom));
    var gone = false;
    for (var i = 0; i < 30; i++) {
      await ski(tester);
      gone = gone || !seesMe();
      expect((map.whereIs(top), map.whereIs(bottom)), before, reason: 'after ${(i + 1) * 20} s');
    }
    expect(gone, isTrue, reason: 'otherwise there was nothing to go after');
  }

  testWidgets('goes along and leaves the zoom as it is', (tester) async {
    await open(tester);
    final lift = demoSkiMap.lifts.first;
    for (final zoom in [15.5, 14.0, 16.2]) {
      map.moveTo(here(), zoom);
      double length() => (map.whereIs(lift.top) - map.whereIs(lift.bottom)).distance;
      final before = length();
      await expectAlong(tester);
      expect(length(), closeTo(before, before / 1000));
    }
  });

  final hands = <String, Future<void> Function(WidgetTester tester)>{
    'a drag': (tester) => tester.dragFrom(free.center, const Offset(0, 40)),
    'a double tap': (tester) async {
      final at = nothing();
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(at);
    },
    'two fingers': (tester) async {
      final one = await tester.startGesture(nothing());
      final two = await tester.startGesture(nothing() + const Offset(60, 0));
      await one.up();
      await two.up();
    },
  };
  for (final MapEntry(key: name, value: move) in hands.entries) {
    testWidgets('stays where $name left it, until the location button', (tester) async {
      await open(tester);
      lookClosely();
      await move(tester);
      await tester.settle();
      await expectStill(tester);
      await tester.tap(find.byTooltip(S.locateMe));
      await tester.settle();
      expect(seesMe(), isTrue);
      await expectAlong(tester);
    });
  }

  testWidgets('a trembling tap is no hand that moves the map', (tester) async {
    await open(tester);
    lookClosely();
    final finger = await tester.startGesture(nothing());
    await finger.moveBy(const Offset(2, 3));
    await finger.up();
    await tester.settle();
    await expectAlong(tester);
  });

  void hit(WidgetTester tester, MapHit hit) =>
      tester.widget<SkiMapView>(find.byType(SkiMapView)).onTap!(hit);

  final chosen = {
    'a lift': MapHit(lift: demoSkiMap.lifts.first),
    'a piste': MapHit(piste: demoSkiMap.pistes.first, at: demoSkiMap.pistes.first.line.first),
    'a hut': MapHit(place: demoSkiMap.places.firstWhere((p) => p.kind != PlaceKind.toilets)),
  };
  for (final MapEntry(key: name, value: what) in chosen.entries) {
    testWidgets('$name stays in sight while it is looked at', (tester) async {
      await open(tester);
      lookClosely();
      hit(tester, what);
      await tester.settle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await expectStill(tester);
      await tester.closeSheet();
      await expectAlong(tester);
    });
  }

  testWidgets('a search result stays in sight, also without its sheet', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip(S.search));
    await tester.settle();
    await tester.enterText(find.byType(TextField), 'versingban');
    await tester.settle();
    await tester.tap(find.byType(FindMark).first);
    await tester.settle();
    expect(find.byType(BottomSheet), findsOneWidget);
    lookClosely();
    await expectStill(tester);
    await tester.closeSheet();
    lookClosely();
    await expectStill(tester);
    await tester.tap(find.byTooltip(S.locateMe));
    await tester.settle();
    await expectAlong(tester);
  });

  testWidgets('the meeting point stays in sight', (tester) async {
    await open(tester);
    hit(tester, chosen['a hut']!);
    await tester.settle();
    await tester.tapText(S.meetHere);
    lookClosely();
    hit(tester, const MapHit(meet: true));
    await tester.settle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await expectStill(tester);
    await tester.closeSheet();
    await expectStill(tester);
  });

  testWidgets('the map stays while taps make a route', (tester) async {
    await open(tester);
    lookClosely();
    await tester.pullUpPanel();
    await tester.scrollTo(RouteS.plan);
    await tester.tapText(RouteS.plan);
    expect(find.text(RouteS.tapGoal), findsOneWidget);
    await expectStill(tester);
  });

  testWidgets('a friend is watched instead of me, also after a new start', (tester) async {
    await open(tester, recording: false);
    await tester.pullUpPanel();
    await tester.tapText('Lena');
    Offset lena() => map.whereIs(
      world.group.view.value.others.firstWhere((m) => m.name == 'Lena').position!.geo,
    );
    await world.recorder.start();
    for (var i = 0; i < 12; i++) {
      final before = map.whereIs(demoSkiMap.lifts.first.top);
      world.tick(20);
      await tester.pump();
      expect(map.whereIs(demoSkiMap.lifts.first.top), before, reason: 'my way is no reason');
      await tester.pump(const Duration(seconds: 20));
      await tester.settle();
      expect(free.inflate(20).contains(lena()), isTrue, reason: 'after ${(i + 1) * 20} s');
    }
  });

  group('a recording that begins', () {
    testWidgets('by itself does not interrupt a look around', (tester) async {
      await open(tester, recording: false);
      await tester.dragFrom(free.center, const Offset(0, 40));
      map.moveTo(demoSkiMap.lifts.last.top, 15.5);
      await world.recorder.start();
      await expectStill(tester);
    });

    testWidgets('with the button shows me', (tester) async {
      await open(tester, recording: false);
      await tester.dragFrom(free.center, const Offset(0, 40));
      map.moveTo(demoSkiMap.lifts.last.top, 15.5);
      await tester.tapText(S.start);
      await expectAlong(tester);
    });
  });
}
