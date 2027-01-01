import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/clock.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/demo/demo_services.dart' show DemoWorld;
import 'package:skitogether/ui/map/map_hit.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/route/pick_band.dart';
import 'package:skitogether/ui/route/route_goal.dart';
import 'package:skitogether/ui/route/route_page.dart';
import 'package:skitogether/ui/route/route_strings.dart';
import 'package:skitogether/ui/route/route_watch.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';
import 'painted_map.dart';

final _medrig = demoSkiMap.liftById['w51842448']!;
final _versing = demoSkiMap.liftById['w302156628']!;
final _piste31 = demoSkiMap.pisteById['w378888575']!;
final _hut = demoSkiMap.places.firstWhere((p) => p.name == 'Versingalpe');

GeoPoint _middle(List<GeoPoint> line) => line[line.length ~/ 2];

extension on DemoWorld {
  SharedRoute? get mine => services.routes.book.value.following;
}

extension on WidgetTester {
  SkiMapView get map => widget<SkiMapView>(find.byType(SkiMapView).last);

  Future<void> tapMap(MapHit? hit) async {
    map.onTap!(hit);
    await settle();
  }

  Future<void> tapPiste(Piste piste) => tapMap(MapHit(piste: piste, at: _middle(piste.line)));

  Future<void> tapLift(Lift lift) => tapMap(MapHit(lift: lift, at: _middle(lift.line)));

  Future<void> tapHut() => tapMap(MapHit(place: _hut));

  Future<void> plan() async {
    await pullUpPanel();
    await scrollTo(RouteS.plan);
    await tapText(RouteS.plan);
  }

  Future<void> tapUndo() async {
    await tap(find.widgetWithText(SnackBarAction, S.undo));
    await settle();
  }

  Future<void> openRoute(String name) async {
    await tap(find.textContaining('$name, until').hitTestable());
    await settle();
  }
}

/// The phone does not know where it is.
void _lost(DemoWorld world) => world.recorder.place = const Stream.empty();

void main() {
  setUpUi();

  for (final (name, dark, scale) in [
    ('light', false, 1.0),
    ('dark', true, 1.0),
    ('large', false, 1.3),
  ]) {
    testWidgets('a tap on a piste leads to that very point, $name', (tester) async {
      final world = await tester.openApp(dark: dark, textScale: scale);
      await tester.tapPiste(_piste31);
      await tester.shoot('pick_1_piste_$name');
      expect(find.widgetWithText(FilledButton, RouteS.here), findsOneWidget);
      await tester.tapText(RouteS.here);
      final end = world.mine!.stops.last;
      expect(distanceM(end.geo, _middle(_piste31.line)), lessThan(20));
      expect(end.featureId, _piste31.id);
      expect(
        tester.map.scene.track.expand((l) => l.points).any((p) => distanceM(p, end.geo) < 20),
        isTrue,
      );
      await tester.shoot('pick_2_route_$name');

      // From there on to a hut, and back again.
      await tester.tapHut();
      await tester.shoot('pick_3_hut_$name');
      await tester.tapText(RouteS.addHere);
      expect(world.mine!.stops.last.label, 'Versingalpe');
      expect(world.mine!.stops.length, greaterThan(2));
      await tester.shoot('pick_4_longer_$name');
      await tester.tapUndo();
      expect(world.mine!.stops.last.featureId, _piste31.id);
    });

    testWidgets('tap after tap makes a route of the group, $name', (tester) async {
      final world = await tester.openApp(dark: dark, textScale: scale);
      await tester.plan();
      expect(find.text(RouteS.tapGoal), findsOneWidget);
      // The panel makes way for the map.
      final panel = find.byTooltip(S.whereToMeet).hitTestable();
      expect(panel, findsNothing);
      await tester.shoot('pick_5_goal_$name');
      await tester.tapLift(_medrig);
      expect(find.text(RouteS.tapNext), findsOneWidget);
      await tester.tapPiste(_piste31);
      await tester.tapHut();
      await tester.shoot('pick_6_next_$name');
      await tester.tapText(S.done);
      expect(find.text(RouteS.tapNext), findsNothing);
      await tester.shoot('pick_6_done_$name');
      expect(panel, findsOneWidget);

      await tester.openRoute('Versingalpe');
      await tester.shoot('pick_7_page_$name');
      await tester.tapText(RouteS.share);
      await tester.shoot('pick_8_share_$name');
      await tester.tap(find.widgetWithText(FilledButton, RouteS.share).hitTestable());
      await tester.settle();
      expect(world.group.view.value.group!.route!.stops.last.label, 'Versingalpe');
      expect(world.services.routes.book.value.saved, hasLength(1));
    });

    testWidgets('junctions are dots to tap, any other place takes a long press, $name', (
      tester,
    ) async {
      final world = await tester.openApp(dark: dark, textScale: scale);
      final map = tester.state<PaintedMapState>(find.byType(PaintedMap));
      expect(tester.map.scene.junctions, isEmpty);
      map.moveTo(_piste31.line.first, 15);
      await tester.settle();
      // One with nothing else around it.
      final junction = tester.map.scene.junctions.firstWhere(
        (j) => hitTest(tester.map.scene, j.at, 40, zoom: 15)?.junction == j && j.label.isNotEmpty,
      );
      map.moveTo(junction.at, 15);
      await tester.settle();
      await tester.tapAt(tester.getTopLeft(find.byType(PaintedMap)) + map.whereIs(junction.at));
      await tester.settle();
      expect(find.text(S.junction(junction.label)), findsOneWidget);
      await tester.shoot('pick_junction_$name');
      await tester.tapText(RouteS.here);
      expect(world.mine!.stops.last.label, S.junction(junction.label));

      final spot = GeoPoint(_hut.point.lat + 0.0012, _hut.point.lon + 0.001);
      tester.map.onLongPress!(spot, 20);
      await tester.settle();
      await tester.shoot('pick_spot_$name');
      expect(find.text(RouteS.here), findsOneWidget);
    });

    testWidgets('a place of my own is saved, found, a goal, and deleted, $name', (tester) async {
      final world = await tester.openApp(dark: dark, textScale: scale);
      final map = tester.state<PaintedMapState>(find.byType(PaintedMap));
      List<OwnPlace> own() => world.services.routes.book.value.places;
      final spot = GeoPoint(_hut.point.lat + 0.0012, _hut.point.lon + 0.001);
      map.moveTo(spot, 15);
      await tester.settle();
      tester.map.onLongPress!(spot, 20);
      await tester.settle();
      await tester.tapText(RouteS.savePlace);
      await tester.enterText(find.byType(TextField), 'Sunny bench');
      await tester.shoot('own_1_name_$name');
      await tester.tapText(RouteS.save);
      expect(own(), [OwnPlace(spot, 'Sunny bench')]);
      expect(tester.map.scene.ownPlaces, own());
      expect(tester.map.scene.spots, isEmpty);
      await tester.shoot('own_2_map_$name');

      await tester.tap(find.byTooltip(S.search));
      await tester.settle();
      await tester.shoot('own_3_search_$name');
      await tester.tapText('Sunny bench');
      await tester.shoot('own_4_sheet_$name');
      await tester.tapText(RouteS.here);
      expect(world.mine!.stops.last.label, 'Sunny bench');

      await tester.tapMap(hitTest(tester.map.scene, spot, 20, zoom: 9));
      await tester.tapText(RouteS.deletePlace);
      expect(own(), isEmpty);
      await tester.tapUndo();
      expect(own(), hasLength(1));
      expect(world.mine, isNotNull);
    });
  }

  testWidgets('a tap on empty ground does nothing, unless a route is being made', (tester) async {
    await tester.openApp();
    await tester.tapMap(null);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text(RouteS.nothingHere), findsNothing);
    await tester.plan();
    await tester.tapMap(null);
    expect(find.text(RouteS.nothingHere), findsOneWidget);
  });

  testWidgets('without a position the start is asked for, and nothing else', (tester) async {
    final world = await tester.openApp(inGroup: false, recording: false, prepare: _lost);
    await tester.tapHut();
    await tester.tapText(RouteS.here);
    expect(find.text(RouteS.tapStart), findsOneWidget);
    expect(find.text('Versingalpe'), findsOneWidget);
    await tester.shoot('pick_start');
    await tester.tapLift(_medrig);
    expect(find.text(RouteS.tapStart), findsNothing);
    expect(world.mine!.stops.last.label, 'Versingalpe');
    expect(distanceM(world.mine!.stops.first.geo, _medrig.top), lessThan(30));
  });

  testWidgets('without a recording a route begins where the phone is', (tester) async {
    final here = _medrig.top;
    final world = await tester.openApp(
      inGroup: false,
      recording: false,
      prepare: (w) =>
          w.recorder.place = Stream.value(TrackPoint(time: uiNow(), lat: here.lat, lon: here.lon)),
    );
    await tester.tapHut();
    await tester.tapText(RouteS.here);
    expect(find.text(RouteS.tapStart), findsNothing);
    expect(world.mine!.stops.last.label, 'Versingalpe');
    expect(distanceM(world.mine!.stops.first.geo, here), lessThan(30));
  });

  testWidgets('without a name a place of my own is called after where it is', (tester) async {
    final world = await tester.openApp();
    final top = _versing.top;
    tester.map.onLongPress!(top, 20);
    await tester.settle();
    await tester.tapText(RouteS.savePlace);
    await tester.tapText(RouteS.save);
    expect(world.services.routes.book.value.places.single.label, S.liftTop('Versingbahn'));

    // Held again, it is that place, not a new one.
    tester.map.onLongPress!(top, 20);
    await tester.settle();
    expect(find.text(RouteS.savePlace), findsNothing);
    expect(find.text(RouteS.deletePlace), findsOneWidget);
  });

  testWidgets('taps are taken back one by one', (tester) async {
    final world = await tester.openApp(inGroup: false);
    await tester.plan();
    await tester.tapLift(_medrig);
    final first = world.mine!.stops.length;
    await tester.tapPiste(_piste31);
    expect(world.mine!.stops.length, greaterThan(first));
    final undo = find.byTooltip(S.undo);
    await tester.tap(undo);
    await tester.settle();
    expect(world.mine!.stops, hasLength(first));
    await tester.tap(undo);
    await tester.settle();
    expect(world.mine, isNull);
    expect(find.text(RouteS.tapGoal), findsOneWidget);
    expect(undo, findsNothing);
    await tester.tap(find.byTooltip(S.cancel));
    await tester.settle();
    expect(find.text(RouteS.tapGoal), findsNothing);
  });

  testWidgets('warnings make room while taps make a route', (tester) async {
    await tester.openApp(
      prepare: (world) => world.recorder.issues = [
        RecordingIssue.batteryOptimization,
        RecordingIssue.backgroundLocation,
      ],
    );
    final warning = find.text(S.notAllAllowed);
    expect(warning, findsOneWidget);
    await tester.plan();
    expect(warning, findsNothing);
    await tester.tapLift(_medrig);
    await tester.tapText(S.done);
    expect(warning, findsOneWidget);
  });

  testWidgets('back ends the taps, not the app', (tester) async {
    final world = await tester.openApp(inGroup: false);
    await tester.plan();
    await tester.tapLift(_medrig);
    await tester.binding.handlePopRoute();
    await tester.settle();
    expect(find.text(RouteS.tapNext), findsNothing);
    expect(world.mine, isNotNull);
  });

  testWidgets('another start, and one more stop, from the page of the route', (tester) async {
    final world = await tester.openApp(inGroup: false);
    await tester.tapHut();
    await tester.tapText(RouteS.here);
    await tester.openRoute('Versingalpe');
    await tester.tap(find.byTooltip(S.more).hitTestable().last);
    await tester.settle();
    await tester.tapText(RouteS.changeStart);
    expect(find.byType(RoutePage), findsNothing);
    await tester.tapLift(_medrig);
    expect(distanceM(world.mine!.stops.first.geo, _medrig.top), lessThan(30));
    expect(world.mine!.stops.last.label, 'Versingalpe');

    await tester.openRoute('Versingalpe');
    await tester.tapText(RouteS.addStop);
    await tester.tapLift(_versing);
    await tester.tapText(S.done);
    expect(world.mine!.stops.last.featureId, _versing.id);
  });

  testWidgets('alone: saved, removed and loaded again', (tester) async {
    final world = await tester.openApp(inGroup: false);
    await tester.tapHut();
    await tester.tapText(RouteS.here);
    await tester.openRoute('Versingalpe');
    expect(find.text(RouteS.share), findsNothing);
    await tester.tapText(RouteS.save);
    await tester.tapText(RouteS.save);
    expect(world.services.routes.book.value.saved, hasLength(1));
    expect(find.text(RouteS.save), findsNothing);

    await tester.tap(find.byTooltip(S.more).hitTestable().last);
    await tester.settle();
    await tester.tapText(RouteS.remove);
    expect(world.mine, isNull);
    // Until the message with "Undo" no longer lies over the button.
    await tester.pump(const Duration(seconds: 9));
    await tester.settle();
    await tester.pullUpPanel();
    await tester.scrollTo(RouteS.savedRoutes);
    await tester.tapText(RouteS.savedRoutes);
    await tester.shoot('pick_saved');
    await tester.tapText('Versingalpe');
    expect(world.mine!.stops.last.label, 'Versingalpe');
  });

  testWidgets('one route takes the place of another, which can come back', (tester) async {
    final world = await tester.openApp(inGroup: false);
    await tester.tapHut();
    await tester.tapText(RouteS.here);
    await tester.tapLift(_versing);
    await tester.tapText(RouteS.here);
    expect(find.text(RouteS.replaced), findsOneWidget);
    expect(world.mine!.stops.last.featureId, _versing.id);
    await tester.tapUndo();
    expect(world.mine!.stops.last.label, 'Versingalpe');
  });

  for (final (name, admin, dark, scale) in [
    ('admin light', true, false, 1.0),
    ('admin large', true, false, 1.3),
    ('member dark', false, true, 1.0),
  ]) {
    testWidgets('a stop on the route of the group is mine until I share it, $name', (tester) async {
      final world = await tester.openApp(dark: dark, textScale: scale);
      await tester.tapPiste(_piste31);
      await tester.tapText(RouteS.here);
      final stops = world.mine!.stops;
      await world.services.group.setRoute('Lunch', stops, startAt: demoNow);
      if (!admin) await world.services.group.setAdmin('me', false);
      await world.services.routes.update(const RouteBook());
      await tester.settle();
      SharedRoute groups() => world.group.view.value.group!.route!;
      final share = find.widgetWithText(OutlinedButton, RouteS.share);
      final back = find.widgetWithText(OutlinedButton, RouteS.showGroups);
      expect([...share.evaluate(), ...back.evaluate()], isEmpty);

      await tester.tapHut();
      await tester.tapText(RouteS.addHere);
      expect(find.text(RouteS.changedMine), findsOneWidget);
      expect(groups().stops.last.featureId, _piste31.id);
      await tester.shoot('pick_mine_${name.replaceAll(' ', '_')}');
      if (admin) {
        // The message lies over the button that stays for later.
        if (scale == 1) {
          await tester.tap(find.widgetWithText(SnackBarAction, RouteS.shareChanged));
        } else {
          await tester.pump(const Duration(seconds: 9));
          await tester.settle();
          await tester.ensureVisible(share);
          await tester.settle();
          await tester.shoot('pick_mine_later_${name.replaceAll(' ', '_')}');
          await tester.tap(share.hitTestable());
        }
        await tester.settle();
        expect(find.text(RouteS.shared), findsOneWidget);
        expect((groups().name, groups().stops.last.label), ('Lunch', 'Versingalpe'));
        expect(groups().startAt, demoNow);
      } else {
        expect(share, findsNothing);
        expect(find.widgetWithText(SnackBarAction, S.undo), findsOneWidget);
        await tester.pump(const Duration(seconds: 9));
        await tester.settle();
        await tester.ensureVisible(back);
        await tester.settle();
        await tester.shoot('pick_mine_later_${name.replaceAll(' ', '_')}');
        await tester.tap(back.hitTestable());
        await tester.settle();
      }
      expect(world.mine, isNull);
      expect([...share.evaluate(), ...back.evaluate()], isEmpty);
      expect(find.textContaining('Lunch, until'), findsOneWidget);
    });
  }

  testWidgets('taps on the route of the group say at the end that it is only mine', (tester) async {
    final world = await tester.openApp();
    await tester.tapPiste(_piste31);
    await tester.tapText(RouteS.here);
    await world.services.group.setRoute('Lunch', world.mine!.stops, startAt: demoNow);
    await world.services.group.setAdmin('me', false);
    await world.services.routes.update(const RouteBook());
    await tester.settle();
    await tester.openRoute('Lunch');
    await tester.tapText(RouteS.addStop);
    await tester.tapText(S.done);
    expect(find.text(RouteS.changedMine), findsNothing);

    await tester.openRoute('Lunch');
    await tester.tapText(RouteS.addStop);
    await tester.tapHut();
    expect(find.text(RouteS.changedMine), findsNothing);
    await tester.tapText(S.done);
    expect(find.text(RouteS.changedMine), findsOneWidget);
    await tester.tapUndo();
    expect(world.mine, isNull);

    await tester.openRoute('Lunch');
    await tester.tap(find.byTooltip(S.more).hitTestable().last);
    await tester.settle();
    await tester.tapText(RouteS.changeStart);
    await tester.tapLift(_versing);
    expect(world.mine, isNotNull);
    expect(find.text(RouteS.changedMine), findsOneWidget);
  });

  testWidgets('a search that takes long says so, and ends with the route', (tester) async {
    final world = await tester.openApp(inGroup: false);
    final here = Completer<GeoPoint?>();
    RouteScope.of(tester.element(find.byType(PickBand)), listen: false).picker.locate = () =>
        here.future;
    world.recorder.live.value = const LiveSnapshot(status: RecorderStatus.idle);
    await tester.settle();
    await tester.tapHut();
    await tester.tap(find.text(RouteS.here));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text(RouteS.loading), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text(RouteS.loading), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.shoot('pick_slow');
    here.complete(_medrig.top);
    await tester.settle();
    expect(find.text(RouteS.loading), findsNothing);
    expect(world.mine!.stops.last.label, 'Versingalpe');
  });

  testWidgets('a place no way leads to says why and changes nothing', (tester) async {
    final world = await tester.openApp(inGroup: false);
    tester.map.onLongPress!(const GeoPoint(48, 12), 20);
    await tester.settle();
    await tester.tapText(RouteS.here);
    expect(find.text(S.noWay(OutOfReach.goalOffMap)), findsOneWidget);
    expect(world.mine, isNull);
  });

  testWidgets('what one likes to ski is asked first, but not while recording', (tester) async {
    void neverAsked(DemoWorld world) =>
        world.settings.settings.value = world.settings.settings.value.copyWith(pisteAsked: false);
    var world = await tester.openApp(prepare: neverAsked);
    await tester.tapHut();
    await tester.tapText(RouteS.here);
    expect(world.mine, isNotNull);
    expect(find.text(S.askHardest), findsNothing);

    world = await tester.openApp(
      recording: false,
      prepare: (w) {
        neverAsked(w);
        _lost(w);
      },
    );
    await tester.tapHut();
    await tester.tapText(RouteS.here);
    expect(find.text(S.askHardest), findsOneWidget);
    await tester.tapText(S.upToPiste(Difficulty.easy));
    expect(find.text(RouteS.tapStart), findsOneWidget);
  });

  test('a piste in sections begins where no other section leads to', () {
    Piste section(String id, double from, double to) => Piste(
      id: id,
      difficulty: Difficulty.easy,
      ref: '7',
      line: [GeoPoint(47 - from, 10), GeoPoint(47 - to, 10)],
      areaIds: const [],
    );
    final goal = RouteGoal.pisteStart('Piste 7', [
      section('lower', 0.01, 0.02),
      section('upper', 0, 0.01),
    ]);
    expect([for (final p in goal.points) p.at], [const GeoPoint(47, 10)]);
  });
}
