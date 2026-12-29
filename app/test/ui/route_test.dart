import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/demo/demo_services.dart' show DemoWorld;
import 'package:skitogether/ui/map/map_camera.dart';
import 'package:skitogether/ui/map/map_tag.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/route/option_tags.dart';
import 'package:skitogether/ui/route/route_strings.dart';
import 'package:skitogether/ui/route/route_tile.dart';
import 'package:skitogether/ui/route/route_tools.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

const _medrig = 'w51842448';
const _versing = 'w302156628';
const _piste31 = 'w378888575';

extension on WidgetTester {
  Future<void> openPlanner() async {
    await pullUpPanel();
    await scrollTo(RouteS.plan);
    await tapText(RouteS.plan);
  }

  Future<void> tapMap(GeoPoint at) async {
    widget<SkiMapView>(find.byType(SkiMapView).last).onTapAt!(at, 60);
    await settle();
  }

  Future<void> tapLift(DemoWorld world, String id) =>
      tapMap(_middle(world.services.mapData.view.value.map.liftById[id]!.line));

  Future<void> tapPiste(DemoWorld world, String id) =>
      tapMap(_middle(world.services.mapData.view.value.map.pisteById[id]!.line));

  Future<void> tapButton(String label) async {
    await tap(
      find.ancestor(of: find.text(label), matching: find.bySubtype<ButtonStyleButton>()).last,
    );
    await settle();
  }

  /// The group has been on its way for half an hour.
  Future<void> shareRoute(DemoWorld world) async {
    final tools = await RouteTools.of(world.services);
    final lift = tools.map.liftById[_medrig]!;
    var plan = tools.planner.begin(RouteStart(lift.bottom, lift: lift));
    for (final id in [_medrig, _piste31, _versing, _piste31, _versing, _piste31]) {
      plan = tools.planner.add(plan, id) ?? plan;
    }
    await world.services.group.setRoute(
      'See am Mittag',
      plan.toStops(startLabel: RouteS.start),
      startAt: demoNow.subtract(const Duration(minutes: 30)),
    );
    await settle();
  }
}

GeoPoint _middle(List<GeoPoint> line) => line[line.length ~/ 2];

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
  setUpAll(() => RouteTools.inBackground = false);

  for (final (name, dark, scale) in [
    ('light', false, 1.0),
    ('dark', true, 1.0),
    ('large', false, 1.3),
  ]) {
    testWidgets('plan and share, $name', (tester) async {
      final world = await tester.openApp(dark: dark, textScale: scale);
      await tester.openPlanner();
      expect(find.text(RouteS.tapStart), findsOneWidget);
      await tester.shoot('route_1_start_$name');

      await tester.tapLift(world, _medrig);
      await tester.shoot('route_2_begun_$name');
      await tester.tapLift(world, _medrig);
      await tester.tapPiste(world, _piste31);
      await tester.tapLift(world, _versing);
      await tester.shoot('route_3_plan_$name');

      await tester.tapButton(RouteS.share);
      await tester.shoot('route_4_save_$name');
      await tester.tapButton(RouteS.share);
      expect(world.services.group.view.value.group!.route!.stops, hasLength(4));
      expect(world.services.routes.book.value.saved, hasLength(1));
      expect(find.byType(RouteTile), findsOneWidget);
      await tester.shoot('route_5_shared_$name');
    });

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

  testWidgets('what can follow has its name on the map, to be tapped too', (tester) async {
    final world = await tester.openApp(inGroup: false);
    List<MapTag> tags() => tester.widget<SkiMapView>(find.byType(SkiMapView).last).scene.tags;
    await tester.openPlanner();
    expect(tags(), isEmpty);
    await tester.tapLift(world, _medrig);
    expect(tags().single.title, 'Medrigjochbahn');

    // The end of the name, well beside the line, but a finger may be off by 60 m.
    final tag = tags().single;
    final perPixel = 60 / fingerPx;
    final end = tag.at.lon + (tag.size.width / 2 - 4) * perPixel / 76000;
    await tester.tapMap(GeoPoint(tag.at.lat, end));
    expect(find.textContaining('1 lift'), findsOneWidget);
    expect(tags(), isNotEmpty);
    await tester.tapButton(RouteS.undo);
    await tester.tapButton(RouteS.undo);
    expect(tags(), isEmpty);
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

  testWidgets('names on the map never cover each other', (tester) async {
    final world = await tester.openApp(inGroup: false);
    final tools = await RouteTools.of(world.services);
    const size = Size(384, 832), padding = EdgeInsets.fromLTRB(36, 118, 36, 260);
    var most = 0;
    for (final lift in tools.map.lifts) {
      var plan = tools.planner.begin(RouteStart(lift.bottom, lift: lift));
      plan = tools.planner.add(plan, lift.id) ?? plan;
      final options = tools.planner.options(plan);
      final camera = MapCamera.fit(
        [for (final o in options) ...o.line, lift.top],
        size,
        padding: padding,
      );
      final tags = placeTags(
        options,
        camera: camera,
        size: size,
        free: padding.deflateRect(Offset.zero & size),
        tagOf: (option, at) => MapTag(
          at: at,
          title: option.piste?.ref ?? option.lift?.name ?? '',
          note: '12 min',
          color: const Color(0xFF0E1A24),
        ),
      ).values;
      final boxes = [
        for (final t in tags)
          Rect.fromCenter(
            center: camera.project(t.at, size),
            width: t.size.width,
            height: t.size.height,
          ),
      ];
      for (final (i, a) in boxes.indexed) {
        expect(boxes.skip(i + 1).any(a.overlaps), isFalse);
      }
      if (boxes.length > most) most = boxes.length;
    }
    expect(most, inInclusiveRange(2, 3));
  });

  testWidgets('undo goes back step by step to the start', (tester) async {
    final world = await tester.openApp(inGroup: false);
    await tester.openPlanner();
    await tester.tapLift(world, _medrig);
    await tester.tapLift(world, _medrig);
    await tester.tapPiste(world, _piste31);
    expect(find.textContaining('2 runs'), findsOneWidget);

    await tester.tap(find.byTooltip(RouteS.startOver));
    await tester.settle();
    expect(find.text(RouteS.tapStart), findsOneWidget);
    await tester.tap(find.widgetWithText(SnackBarAction, RouteS.undo));
    await tester.settle();
    expect(find.textContaining('2 runs'), findsOneWidget);

    await tester.tapButton(RouteS.undo);
    expect(find.text('1 lift, 0 runs'), findsOneWidget);
    await tester.tapButton(RouteS.undo);
    expect(find.text(RouteS.tapNext), findsOneWidget);
    await tester.tapButton(RouteS.undo);
    expect(find.text(RouteS.tapStart), findsOneWidget);
  });

  testWidgets('alone: saved, followed, stopped and loaded again', (tester) async {
    final world = await tester.openApp(inGroup: false);
    await tester.openPlanner();
    await tester.tapLift(world, _medrig);
    await tester.tapLift(world, _medrig);
    expect(find.text(RouteS.share), findsNothing);
    await tester.tapButton(RouteS.save);
    await tester.tapButton(RouteS.save);
    final book = world.services.routes.book;
    expect(book.value.following!.stops, hasLength(2));

    await tester.tap(find.textContaining('Medrigjochbahn, until').hitTestable());
    await tester.settle();
    await tester.tap(find.byTooltip(S.more).hitTestable().last);
    await tester.settle();
    await tester.tapText(RouteS.stop);
    expect(book.value.following, isNull);
    expect(book.value.saved, hasLength(1));

    await tester.openPlanner();
    await tester.tapText(RouteS.savedRoutes);
    await tester.tapText('Medrigjochbahn');
    expect(find.text('1 lift, 0 runs'), findsOneWidget);
  });

  testWidgets('a plan left behind is still there', (tester) async {
    final world = await tester.openApp();
    await tester.openPlanner();
    await tester.tapLift(world, _medrig);
    await tester.tapLift(world, _medrig);
    await tester.closeSheet();
    await tester.tapText(RouteS.plan);
    expect(find.text('1 lift, 0 runs'), findsOneWidget);
  });

  testWidgets('a tap on nothing says what to do', (tester) async {
    await tester.openApp();
    await tester.openPlanner();
    await tester.tapMap(const GeoPoint(47, 11));
    expect(find.text(RouteS.nothingHere), findsOneWidget);
  });
}
