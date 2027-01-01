import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/clock.dart';
import 'package:skitogether/ui/demo/demo_services.dart' show DemoWorld;
import 'package:skitogether/ui/route/route_rows.dart';
import 'package:skitogether/ui/route/route_strings.dart';
import 'package:skitogether/ui/route/route_tile.dart';
import 'package:skitogether/ui/route/route_tools.dart';
import 'package:skitogether/ui/route/route_watch.dart';
import 'package:skitogether/ui/route/way_view.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

const _medrig = 'w51842448';
const _versing = 'w302156628';
const _piste31 = 'w378888575';

extension on WidgetTester {
  Future<void> shareRoute(
    DemoWorld world, {
    Duration begunAgo = const Duration(minutes: 30),
  }) async {
    final tools = await RouteTools.of(world.services);
    final lift = tools.map.liftById[_medrig]!;
    var plan = tools.planner.begin(RouteStart(lift.bottom, lift: lift));
    for (final id in [_medrig, _piste31, _versing, _piste31, _versing, _piste31]) {
      plan = tools.planner.add(plan, id) ?? plan;
    }
    await world.services.group.setRoute(
      'See am Mittag',
      plan.toStops(startLabel: RouteS.start),
      startAt: demoNow.subtract(begunAgo),
    );
    await settle();
  }
}

/// From [minute] after now on.
Segment _segment(SegmentKind kind, num minute, [String? id]) => Segment(
  kind: kind,
  startIndex: 0,
  endIndex: 1,
  start: demoNow.add(Duration(seconds: (minute * 60).round())),
  end: demoNow.add(Duration(seconds: (minute * 60).round() + 480)),
  distanceM: 1000,
  ascentM: 0,
  descentM: 0,
  featureId: id,
);

/// A map of one lift that takes ten minutes.
class _OneLift extends Fake implements MapDataController {
  _OneLift(this._lift);

  final Lift _lift;

  @override
  late final view = ValueNotifier(
    MapDataView(
      status: MapDataStatus.ready,
      map: SkiMap(areas: const [], lifts: [_lift], pistes: const []),
    ),
  );

  @override
  LiftEstimate liftEstimate(Lift lift) =>
      const LiftEstimate(seconds: 600, source: LiftEstimateSource.guess);
}

void main() {
  setUpUi();

  for (final (name, dark, scale) in [
    ('light', false, 1.0),
    ('dark', true, 1.0),
    ('large', false, 1.3),
  ]) {
    testWidgets('on the way, $name', (tester) async {
      final world = await tester.openApp(dark: dark, textScale: scale);
      await tester.shareRoute(world);
      await tester.shoot('route_6_tab_$name');
      await tester.tap(find.textContaining('See am Mittag, until').hitTestable());
      await tester.settle();
      await tester.shoot('route_7_page_$name');
      await world.services.group.setAway(true);
      await tester.settle();
      await tester.tapText(RouteS.backToGroup);
      expect(find.text(RouteS.theGroup), findsOneWidget);
      await tester.shoot('route_8_back_$name');
      await tester.closeSheet();
      await tester.closeSheet();
      await tester.shoot('route_9_stray_$name');
    });
  }

  late DemoWorld world;
  late RouteWatch watch;

  /// Puts people on the way at so many minutes after its start, others far away.
  Future<void> see(
    WidgetTester tester,
    num minutes,
    Map<String, double?> at, {
    Set<String> away = const {},
    Set<String>? people,
    List<(String, num)> rode = const [],
  }) async {
    final now = demoNow.add(Duration(seconds: (minutes * 60).round()));
    uiNow = () => now;
    GeoPoint placeOf(double? minute) {
      final track = watch.track!;
      if (minute == null) return const GeoPoint(47.2, 10.2);
      var metres = 0.0;
      while (metres < track.metres && track.secondsTo(metres + 10, 1) < minute * 60) {
        metres += 10;
      }
      return track.placeAt(metres);
    }

    final group = world.services.group.view as ValueNotifier<GroupView>;
    final live = world.services.recorder.live as ValueNotifier<LiveSnapshot>;
    final state = group.value.group!;
    final mine = placeOf(at['me']);
    live.value = LiveSnapshot(
      status: RecorderStatus.recording,
      last: TrackPoint(time: now, lat: mine.lat, lon: mine.lon),
      segments: [
        for (final (lift, minute) in rode) ...[
          _segment(SegmentKind.lift, minute, lift),
          _segment(SegmentKind.run, minute + 9),
        ],
      ],
    );
    group.value = GroupView(
      link: GroupLink.online,
      myId: 'me',
      group: GroupState(
        id: state.id,
        name: state.name,
        inviteCode: state.inviteCode,
        expiresAt: state.expiresAt,
        route: state.route!.sharedWith(people),
        members: [
          for (final id in at.keys)
            Member(
              id: id,
              name: id,
              color: 0,
              awaySince: away.contains(id) ? now : null,
              position: LivePosition(lat: placeOf(at[id]).lat, lon: placeOf(at[id]).lon, time: now),
            ),
        ],
      ),
    );
    await tester.settle();
  }

  Future<void> start(WidgetTester tester) async {
    world = await tester.openApp();
    await tester.shareRoute(world, begunAgo: Duration.zero);
    watch = RouteScope.of(tester.element(find.byType(RouteTile)), listen: false);
  }

  group('lost is only who set off and is not with the others:', () {
    final back = find.text(RouteS.backToGroup);

    testWidgets('nobody at the start', (tester) async {
      await start(tester);
      await see(tester, 1, {'me': 0, 'a': 0, 'b': 0});
      expect(watch.group!.memberIds, {'me', 'a', 'b'});
      expect(back, findsNothing);
      // One goes ahead, the others queue.
      await see(tester, 4, {'me': 0, 'a': 5, 'b': 0});
      expect(back, findsNothing);
    });

    testWidgets('not a late joiner, who can still ask for the way', (tester) async {
      await start(tester);
      await see(tester, 1, {'me': null, 'a': 0, 'b': 0});
      await see(tester, 15, {'me': null, 'a': 15, 'b': 14});
      expect(watch.group!.memberIds, {'a', 'b'});
      expect((watch.isApart, watch.isStray), (true, false));
      expect(back, findsNothing);
      await tester.tap(find.textContaining('See am Mittag, until').hitTestable());
      await tester.settle();
      expect(back, findsOneWidget);
      await tester.closeSheet();

      // Waits for them further on.
      await see(tester, 26, {'me': 30, 'a': 26, 'b': 25});
      expect(watch.group!.memberIds, {'me', 'a', 'b'});
      expect(watch.isApart, isFalse);
    });

    testWidgets('the smaller part of a group split in two', (tester) async {
      await start(tester);
      await see(tester, 1, {'me': 0, 'a': 0, 'b': 0, 'c': null});
      await see(tester, 10, {'me': 2, 'a': 10, 'b': 9, 'c': null});
      expect(back, findsNothing);
      await see(tester, 22, {'me': 4, 'a': 22, 'b': 21, 'c': null});
      expect(watch.group!.memberIds, {'a', 'b'});
      expect(back, findsOneWidget);
      // The one who shared the route is the group when the parts are equal.
      await see(tester, 23, {'me': 5, 'a': 23});
      expect(watch.group!.memberIds, {'me'});
      expect(back, findsNothing);
    });

    testWidgets('among those who have the route', (tester) async {
      await start(tester);
      const both = {'me', 'a'};
      await see(tester, 1, {'me': 0, 'a': 0, 'b': 0, 'c': 0}, people: both);
      expect(watch.group!.memberIds, both);
      // The others happen to ski the same way, faster. They are not who I ski with.
      await see(tester, 15, {'me': 14, 'a': 15, 'b': 40, 'c': 41}, people: both);
      expect(watch.group!.memberIds, both);
      expect(back, findsNothing);
      expect({
        for (final row in watch.membersByRow.values)
          for (final m in row) m.id,
      }, both);
    });

    testWidgets('and late in the day hears that lifts close', (tester) async {
      await start(tester);
      await see(tester, 1, {'me': 0, 'a': 0, 'b': 0});
      for (final (minutes, says) in [(22, findsNothing), (180, findsOneWidget)]) {
        await see(tester, minutes, {'me': 0, 'a': 22, 'b': 21});
        await tester.tapText(RouteS.backToGroup);
        expect(find.byType(WayLegs), findsOneWidget);
        expect(find.text(S.meetNeedsLiftYou), says);
        await tester.shoot('back-late-$minutes');
        await tester.closeSheet();
      }
    });

    testWidgets('somebody who sat out only once back', (tester) async {
      await start(tester);
      await see(tester, 1, {'me': 0, 'a': 0, 'b': 0});
      await see(tester, 22, {'me': 4, 'a': 22, 'b': 21}, away: {'me'});
      expect((watch.isApart, watch.isStray), (true, false));
      expect(back, findsNothing);
      await see(tester, 24, {'me': 4, 'a': 24, 'b': 23});
      expect(back, findsOneWidget);
      await tester.shoot('route_9_stray');
    });
  });

  group('at its end the route goes by itself:', () {
    final strip = find.textContaining('See am Mittag');
    final undo = find.widgetWithText(SnackBarAction, S.undo);
    const end = 1000.0;
    const both = [(_medrig, 1), (_versing, 25), (_versing, 50)];
    double minutes(double part) => watch.track!.secondsTo(watch.track!.metres, 1) / 60 * part;

    testWidgets('the group’s from my map only, once', (tester) async {
      await start(tester);
      await see(tester, 1, {'me': 0, 'a': 0, 'b': 0});
      await see(tester, 30, {'me': 29, 'a': 30, 'b': 28});
      await see(tester, minutes(0.8), {'me': minutes(0.8), 'a': minutes(0.8), 'b': 31});
      expect(strip, findsWidgets);
      await see(tester, 90, {'me': end, 'a': end, 'b': end}, rode: both);
      expect(strip, findsNothing);
      expect(find.text(RouteS.done), findsOneWidget);
      expect(world.group.view.value.group!.route, isNotNull);
      await tester.shoot('route_10_arrived');

      await tester.tap(undo);
      await tester.settle();
      await see(tester, 91, {'me': end, 'a': end, 'b': end}, rode: both);
      expect(strip, findsWidgets);
    });

    testWidgets('also when the page of the route is open', (tester) async {
      await start(tester);
      await see(tester, 1, {'me': 0, 'a': 0});
      await see(tester, minutes(0.8), {'me': minutes(0.8), 'a': minutes(0.8)});
      await tester.tap(find.textContaining('See am Mittag, until').hitTestable());
      await tester.settle();
      await see(tester, 90, {'me': end, 'a': end}, rode: both);
      expect(find.byType(RouteTile).hitTestable(), findsNothing);
      expect(strip, findsNothing);
      expect(undo, findsOneWidget);
    });

    testWidgets('an own one, also after the app was closed on the way', (tester) async {
      await start(tester);
      final group = world.group.view.value.group!.route!;
      final routes = world.services.routes;
      Future<void> follow(DateTime setAt) async {
        await routes.update(
          RouteBook(
            following: SharedRoute(name: 'Mine', stops: group.stops, byMemberId: '', setAt: setAt),
            hidden: group.setAt,
          ),
        );
        await tester.settle();
      }

      // Made right where it ends.
      await see(tester, 0, {'me': end});
      await follow(demoNow.add(const Duration(minutes: 1)));
      await see(tester, 2, {'me': end});
      await see(tester, 90, {'me': end});
      expect(routes.book.value.following, isNotNull);

      await see(tester, 91, {'me': end}, rode: both);
      expect(routes.book.value.following, isNull);
    });

    for (final laps in [1, 3]) {
      testWidgets('a round of $laps only after the last lift, however late', (tester) async {
        await start(tester);
        final routes = world.services.routes;
        final tools = await RouteTools.of(world.services);
        final lift = tools.map.liftById[_medrig]!;
        var plan = tools.planner.begin(RouteStart(lift.bottom, lift: lift));
        for (var i = 0; i < laps; i++) {
          plan = tools.planner.add(plan, _medrig)!;
        }
        final stops = plan.toStops(startLabel: RouteS.start);
        await routes.update(
          RouteBook(
            following: SharedRoute(
              name: 'Round',
              stops: [
                ...stops,
                RouteStop(lat: lift.bottom.lat, lon: lift.bottom.lon, label: 'Down again'),
              ],
              byMemberId: '',
              setAt: demoNow.subtract(const Duration(hours: 1)),
            ),
            hidden: world.group.view.value.group!.route!.setAt,
          ),
        );
        await tester.settle();
        final ids = [for (final step in watch.track!.plan.steps) ?step.lift?.id];
        expect(ids, List.filled(laps, _medrig));
        for (var done = 0; done <= laps; done++) {
          expect(routes.book.value.following, isNotNull, reason: '$done rides');
          final rode = [for (var i = 0; i < done; i++) (_medrig, 30 + i * 20)];
          await see(tester, 50 + 20 * done, {'me': 0}, rode: rode);
        }
        expect(routes.book.value.following, isNull);
      });
    }

    testWidgets('not when the others are there', (tester) async {
      await start(tester);
      await see(tester, 1, {'me': 0, 'a': 0, 'b': 0});
      await see(tester, minutes(1), {'me': minutes(0.6), 'a': end, 'b': end});
      expect(strip, findsWidgets);
    });
  });

  testWidgets('on a lift a route starts at its top', (tester) async {
    final world = await tester.openApp(inGroup: false);
    final tools = await RouteTools.of(world.services);
    final lift = tools.map.liftById[_medrig]!;
    final (a, b) = (lift.bottom, lift.top);
    final riding = GeoPoint(a.lat + (b.lat - a.lat) * 0.4, a.lon + (b.lon - a.lon) * 0.4);
    expect(tools.planner.startNear(riding), isNull);
    final start = tools.startFrom(riding);
    expect((start.lift?.id, start.atTop), (_medrig, true));
    expect(start.place, lift.top);
  });

  testWidgets('a piste mapped in sections is one stop', (tester) async {
    final world = await tester.openApp(inGroup: false);
    final planner = (await RouteTools.of(world.services)).planner;
    final belt = world.services.mapData.view.value.map.liftById['w349336978']!;
    var plan = planner.begin(RouteStart(belt.top, lift: belt, atTop: true));
    for (final id in ['w137171225', 'w137171224', _medrig]) {
      plan = planner.add(plan, id)!;
    }
    expect(
      [for (final row in routeRows(RouteTrack(plan))) row.title],
      ['Piste 1', 'Medrigjochbahn'],
    );

    final stops = plan.toStops(startLabel: RouteS.start);
    await world.services.routes.update(
      RouteBook(
        following: SharedRoute(name: 'Piste 1', stops: stops, byMemberId: '', setAt: demoNow),
      ),
    );
    await tester.settle();
    await tester.tap(find.textContaining('Piste 1, until').hitTestable());
    await tester.settle();
    expect(find.widgetWithText(InkWell, 'Piste 1'), findsOneWidget);
    expect(find.text('Medrigjochbahn'), findsOneWidget);
    await tester.shoot('route_sections');
  });

  test('a summary leaves out what there is none of', () {
    expect(RouteS.count(0, 1), '1 run');
    expect(RouteS.count(2, 0), '2 lifts');
    expect(RouteS.count(2, 1), '2 lifts, 1 run');
  });

  test('riding a gondola down is not riding up', () {
    const lift = Lift(
      id: 'g',
      type: LiftType.gondola,
      line: [GeoPoint(47, 10), GeoPoint(47.02, 10)],
      twoWay: true,
    );
    bool? down({required double height, required int minutes}) => RouteTools.ridingNow(
      LiveSnapshot(
        status: RecorderStatus.recording,
        last: TrackPoint(time: demoNow, lat: 47 + 0.02 * height, lon: 10),
        activity: Activity(
          kind: ActivityKind.lift,
          featureId: lift.id,
          since: demoNow.subtract(Duration(minutes: minutes)),
        ),
      ),
      _OneLift(lift),
    )?.down;
    expect(down(height: 0.1, minutes: 9), isTrue);
    expect(down(height: 0.9, minutes: 9), isFalse);
    expect(down(height: 0.1, minutes: 1), isFalse);
  });
}
