import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/common/measure_text.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/demo/demo_services.dart' show DemoWorld;
import 'package:skitogether/ui/map/map_hit.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/route/route_strings.dart';
import 'package:skitogether/ui/route/route_tools.dart';
import 'package:skitogether/ui/route/way_view.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/arrivals.dart';
import 'package:skitogether/ui/together/suggested_place.dart';

import 'harness.dart';

/// In a hut my last place is old: it counts, while the phone looks for a newer one.
void main() {
  setUpUi();

  late DemoWorld world;
  late StreamController<TrackPoint> phoneSays;

  /// How many ask the phone now, and how many of them did before the page opened: the map.
  var asking = 0, before = 0;
  bool looks() => asking > before;

  /// Paused for a while, so that the last place is [age] old.
  Future<void> open(WidgetTester tester, {Duration age = const Duration(minutes: 25)}) async {
    phoneSays = StreamController.broadcast();
    addTearDown(phoneSays.close);
    asking = 0;
    world = await tester.openApp(
      prepare: (world) {
        final now = world.recorder.live.value, last = now.last!;
        world.recorder
          ..place = Stream.multi((page) {
            asking++;
            final fixes = phoneSays.stream.listen(page.add);
            page.onCancel = () {
              asking--;
              return fixes.cancel();
            };
          })
          ..live.value = LiveSnapshot(
            status: RecorderStatus.paused,
            sessionId: now.sessionId,
            startedAt: now.startedAt,
            last: TrackPoint(
              time: demoNow.subtract(age).toUtc(),
              lat: last.lat,
              lon: last.lon,
              ele: last.ele,
            ),
            stats: now.stats,
            segments: now.segments,
            pointCount: now.pointCount,
          );
      },
    );
    before = asking;
  }

  GeoPoint here() => world.recorder.live.value.last!.geo;

  TrackPoint fix(GeoPoint at, {Duration age = Duration.zero, double accuracy = 20}) => TrackPoint(
    time: demoNow.subtract(age).toUtc(),
    lat: at.lat,
    lon: at.lon,
    ele: at.ele,
    accuracy: accuracy,
  );

  /// The end of a lift that is far from here.
  GeoPoint elsewhere() => demoSkiMap.lifts
      .map((l) => l.top)
      .reduce((a, b) => distanceM(a, here()) > distanceM(b, here()) ? a : b);

  final age = find.text(S.myPlaceOld('25 min ago'));

  /// My seconds to each place on screen.
  List<double?> mine(WidgetTester tester) => [
    for (final a in tester.widgetList<Arrivals>(find.byType(Arrivals)))
      if (a.seconds.containsKey('me')) a.seconds['me'],
  ];

  testWidgets('the last place counts at once, and a newer one replaces it', (tester) async {
    await open(tester);
    await tester.tapText(S.whereToMeet);
    expect(looks(), isTrue);
    expect(find.byType(SuggestedPlace), findsWidgets);
    expect(age, findsOneWidget);
    final times = mine(tester);
    expect(times, isNotEmpty);
    await tester.shoot('my-place-old');

    final top = tester.getTopLeft(find.byType(SuggestedPlace).first);
    phoneSays.add(fix(elsewhere()));
    // The places on screen never make way for a spinner.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.byType(CircularProgressIndicator), findsNothing);
    }
    expect(age, findsNothing);
    expect(mine(tester), isNot(times));
    expect(tester.getTopLeft(find.byType(SuggestedPlace).first), top);
    expect(looks(), isFalse);
    await tester.shoot('my-place-new');
  });

  testWidgets('still in the same place: only the age goes', (tester) async {
    await open(tester);
    await tester.tapText(S.whereToMeet);
    final times = mine(tester);
    phoneSays.add(fix(GeoPoint(here().lat + 0.0003, here().lon, here().ele)));
    await tester.settle();
    expect(age, findsNothing);
    expect(mine(tester), times);
  });

  testWidgets('without a usable fix the age stays, and the phone may rest', (tester) async {
    await open(tester);
    await tester.tapText(S.whereToMeet);
    final times = mine(tester);
    phoneSays
      ..add(fix(elsewhere(), age: const Duration(minutes: 5)))
      ..add(fix(elsewhere(), accuracy: 900));
    await tester.settle();
    expect(looks(), isTrue);
    await tester.pump(const Duration(seconds: 20));
    expect(looks(), isFalse);
    expect(age, findsOneWidget);
    expect(mine(tester), times);
  });

  testWidgets('without permission nothing changes', (tester) async {
    await open(tester);
    world.recorder.place = const Stream.empty();
    await tester.tapText(S.whereToMeet);
    expect(age, findsOneWidget);
    expect(find.byType(SuggestedPlace), findsWidgets);
  });

  testWidgets('no look while the last place is recent, and none after closing', (tester) async {
    await open(tester, age: const Duration(minutes: 2));
    await tester.tapText(S.whereToMeet);
    expect(looks(), isFalse);
    expect(find.textContaining('Your position is from'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await open(tester);
    await tester.tapText(S.whereToMeet);
    expect(looks(), isTrue);
    await tester.closeSheet();
    expect(looks(), isFalse);
  });

  testWidgets('who sits out reads nothing about their position', (tester) async {
    await open(tester);
    await tester.tapText(S.whereToMeet);
    await tester.tap(find.widgetWithText(FilterChip, S.you));
    await tester.settle();
    expect(age, findsNothing);
  });

  testWidgets('a place on the map and the meeting point do the same', (tester) async {
    await open(tester);
    final place = demoSkiMap.places.firstWhere(
      (p) => p.kind != PlaceKind.toilets && p.name != null,
    );

    Future<void> check() async {
      expect(age.hitTestable(), findsOneWidget);
      final times = mine(tester);
      phoneSays.add(fix(elsewhere()));
      await tester.settle();
      expect(age, findsNothing);
      expect(mine(tester), isNot(times));
      expect(looks(), isFalse);
    }

    tester.widget<SkiMapView>(find.byType(SkiMapView)).onTap!(MapHit(place: place));
    await tester.settle();
    await tester.shoot('my-place-spot');
    await check();
    await tester.closeSheet();

    await world.group.setMeet(place.point, place.name!);
    await tester.settle();
    await tester.tapText(place.name!);
    await tester.shoot('my-place-meet');
    await check();
  });

  for (final help in [false, true]) {
    testWidgets('the panel of a friend${help ? ' in need' : ''} does the same', (tester) async {
      await open(tester);
      if (help) world.group.needHelp('jonas');
      await tester.settle();
      String myTime() => tester
          .widgetList<Stat>(find.byType(Stat))
          .firstWhere((s) => s.label == S.you)
          .measure
          .toString();
      if (help) {
        await tester.tap(find.text(S.friendNeedsHelp('just now')).hitTestable());
        await tester.settle();
      } else {
        await tester.pullUpPanel();
        await tester.tapText('Jonas');
      }
      expect(age.hitTestable(), findsOneWidget);
      final time = myTime();
      await tester.shoot('my-place-friend-$help');
      phoneSays.add(fix(elsewhere()));
      await tester.settle();
      expect(age, findsNothing);
      expect(myTime(), isNot(time));
      // The emergency numbers go on looking.
      expect(looks(), help);
    });
  }

  testWidgets('the way back to the group does the same', (tester) async {
    await open(tester);
    final tools = await RouteTools.of(world.services);
    final lift = tools.map.liftById['w51842448']!;
    var plan = tools.planner.begin(RouteStart(lift.bottom, lift: lift));
    for (final id in [lift.id, 'w378888575', 'w302156628', 'w378888575']) {
      plan = tools.planner.add(plan, id) ?? plan;
    }
    await world.group.setRoute(
      'Lap',
      plan.toStops(startLabel: RouteS.start),
      startAt: demoNow.subtract(const Duration(minutes: 30)),
    );
    await world.group.setAway(true);
    await tester.settle();
    await tester.tap(find.textContaining('Lap, until').hitTestable());
    await tester.settle();

    final data = world.services.mapData.view as ValueNotifier<MapDataView>;
    final full = data.value;
    data.value = MapDataView(status: MapDataStatus.loading, map: SkiMap.empty());
    await tester.tapText(RouteS.backToGroup);
    expect(find.text(RouteS.loading), findsOneWidget);
    expect(find.text(RouteS.noWayBack), findsNothing);
    data.value = full;
    await tester.settle();

    List<String> way() => [
      for (final n in tester.widgetList<WayNumber>(find.byType(WayNumber))) n.value,
      for (final leg in tester.widget<WayLegs>(find.byType(WayLegs)).way.legs)
        '${leg.lift?.id ?? leg.piste?.id}',
    ];
    expect(looks(), isTrue);
    expect(age.hitTestable(), findsOneWidget);
    final old = way();
    await tester.shoot('my-place-back-old');
    phoneSays.add(fix(elsewhere()));
    await tester.settle();
    expect(age, findsNothing);
    expect(way(), isNot(old));
    expect(looks(), isFalse);
    await tester.shoot('my-place-back-new');
  });

  testWidgets('while the map is loading nobody reads that there is no way', (tester) async {
    await open(tester, age: Duration.zero);
    final data = world.services.mapData.view as ValueNotifier<MapDataView>;
    final place = demoSkiMap.places.firstWhere(
      (p) => p.kind != PlaceKind.toilets && p.name != null,
    );
    await world.group.setMeet(place.point, place.name!);
    void show(MapDataStatus status, SkiMap map) =>
        data.value = MapDataView(status: status, map: map);

    show(MapDataStatus.loading, SkiMap.empty());
    await tester.settle();
    await tester.tapText(place.name!);
    expect(find.text(S.meetTimes), findsOneWidget);
    expect(find.byType(Arrivals), findsNothing);

    show(MapDataStatus.loading, demoSkiMap);
    await tester.settle();
    expect(mine(tester).single, isNotNull);
    await tester.closeSheet();

    // Without a connection there is nothing to wait for.
    show(MapDataStatus.loading, SkiMap.empty());
    await tester.settle();
    await tester.tapText(place.name!);
    expect(find.byType(Arrivals), findsNothing);
    show(MapDataStatus.offline, data.value.map);
    await tester.settle();
    expect(find.text(S.noRoute), findsWidgets);
  });
}
