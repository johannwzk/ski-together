import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/clock.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/demo/demo_services.dart' show DemoWorld;
import 'package:skitogether/ui/pistemap/piste_map_surface.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';
import 'painted_map.dart';
import 'painted_panorama.dart';

/// Without a recording the map finds out by itself where the phone is.
void main() {
  setUpUi();

  final here = demoSkiMap.lifts.last.top;
  final before = demoSkiMap.lifts.first.bottom;

  late StreamController<TrackPoint> phonePlace;
  late DemoWorld world;

  Future<void> open(WidgetTester tester, {bool inGroup = false, FakePisteMaps? maps}) async {
    phonePlace = StreamController.broadcast();
    addTearDown(phonePlace.close);
    world = await tester.openApp(
      recording: false,
      inGroup: inGroup,
      prepare: (w) {
        w.recorder.place = phonePlace.stream;
        if (maps != null) w.pisteMaps = maps;
      },
    );
  }

  Future<void> found(
    WidgetTester tester,
    GeoPoint at, {
    Duration ago = Duration.zero,
    double? accuracy,
  }) async {
    phonePlace.add(
      TrackPoint(time: demoNow.subtract(ago), lat: at.lat, lon: at.lon, accuracy: accuracy),
    );
    await tester.settle();
  }

  Offset onMap(WidgetTester tester, GeoPoint at) =>
      tester.state<PaintedMapState>(find.byType(PaintedMap)).whereIs(at);

  /// In the middle of the part above the panel.
  bool centred(WidgetTester tester, GeoPoint at) =>
      (onMap(tester, at).dx - (56 + phone.width - 124) / 2).abs() < 40;

  testWidgets('it asks only while the map is seen and nothing is recorded', (tester) async {
    await open(tester);
    expect(phonePlace.hasListener, isTrue);

    await tester.tapText(S.tabDay);
    expect(phonePlace.hasListener, isFalse, reason: 'another tab');
    await tester.tapText(S.tabTogether);
    expect(phonePlace.hasListener, isTrue);

    for (final state in [AppLifecycleState.inactive, AppLifecycleState.hidden]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(phonePlace.hasListener, isFalse, reason: 'the phone is in a pocket');
    for (final state in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.settle();
    expect(phonePlace.hasListener, isTrue);

    await world.recorder.start();
    await tester.settle();
    expect(phonePlace.hasListener, isFalse, reason: 'the recording knows it');
  });

  testWidgets('it asks again when nothing came for a minute', (tester) async {
    var asked = 0;
    await open(tester);
    world.recorder.place = Stream.multi((out) {
      asked++;
      out.addStream(phonePlace.stream);
    }, isBroadcast: true);
    await tester.pump(const Duration(seconds: 61));
    expect(asked, 1);
    for (var i = 0; i < 4; i++) {
      await found(tester, here);
      await tester.pump(const Duration(seconds: 30));
    }
    expect(asked, 1, reason: 'places keep coming');
    await tester.pump(const Duration(seconds: 61));
    expect(asked, 2);

    await tester.tapText(S.tabDay);
    await tester.pump(const Duration(minutes: 5));
    expect(asked, 2, reason: 'the map is not seen');
  });

  testWidgets('the map opens where I am, first at the old place, then at the new one', (
    tester,
  ) async {
    await open(tester);
    await found(tester, before, ago: const Duration(hours: 3));
    expect(centred(tester, before), isTrue);
    await found(tester, here);
    expect(centred(tester, here), isTrue);

    // From then on it stays.
    final still = onMap(tester, here);
    await found(tester, before);
    expect(onMap(tester, here), still);
  });

  testWidgets('the location button goes there as soon as the place is known', (tester) async {
    await open(tester, inGroup: true);
    await tester.tap(find.bySemanticsLabel(S.locateMe));
    await tester.settle();
    expect(find.text(S.noPosition), findsOneWidget);
    await found(tester, here);
    expect(centred(tester, here), isTrue);
  });

  testWidgets('but not when the map was moved meanwhile', (tester) async {
    await open(tester, inGroup: true);
    await tester.tap(find.bySemanticsLabel(S.locateMe));
    await tester.settle();
    await tester.dragFrom(const Offset(150, 300), const Offset(0, 40));
    await tester.settle();
    final still = onMap(tester, here);
    await found(tester, here);
    expect(onMap(tester, here), still);
  });

  testWidgets('the piste map on top knows it too', (tester) async {
    await open(tester, maps: FakePisteMaps()..ready());
    await tester.tap(find.byTooltip(S.pisteMap));
    await tester.settle();
    expect(phonePlace.hasListener, isTrue);
    PisteMapSurface surface() => tester.widget(find.byType(PisteMapSurface));
    expect(surface().scene.me, isNull);

    await found(tester, here);
    await tester.pump(const Duration(seconds: 3));
    await tester.settle();
    expect(surface().scene.me, isNotNull);
    expect(surface().meIsOld, isFalse);
  });

  testWidgets('a rough place is not on the piste map, it could be the wrong piste', (tester) async {
    await open(tester, maps: FakePisteMaps()..ready());
    await tester.tap(find.byTooltip(S.pisteMap));
    await tester.settle();
    GeoPoint? me() => tester.widget<PisteMapSurface>(find.byType(PisteMapSurface)).scene.scene.me;
    bool old() => tester.widget<PisteMapSurface>(find.byType(PisteMapSurface)).meIsOld;
    Future<void> then(GeoPoint at, {double? accuracy, Duration ago = Duration.zero}) async {
      await found(tester, at, accuracy: accuracy, ago: ago);
      await tester.pump(const Duration(seconds: 3));
      await tester.settle();
    }

    await then(before, accuracy: 900);
    expect(me(), isNull);
    await then(here, accuracy: 8, ago: const Duration(hours: 1));
    expect(me(), isNotNull);
    expect(old(), isTrue, reason: 'where I was an hour ago');
    await then(here, accuracy: 8);
    expect(old(), isFalse);
    final exact = me();
    await then(before, accuracy: 900);
    expect(me(), exact);
  });

  group('standing still with the piste map open', () {
    late DateTime clock;

    Future<void> openPisteMap(WidgetTester tester) async {
      await open(tester, maps: FakePisteMaps()..ready());
      clock = demoNow;
      uiNow = () => clock;
      await tester.tap(find.byTooltip(S.pisteMap));
      await tester.settle();
    }

    PisteMapSurface surface(WidgetTester tester) => tester.widget(find.byType(PisteMapSurface));

    /// Android says every ten seconds for [minutes] where I am, and when it saw me there.
    Future<void> repeat(WidgetTester tester, {int minutes = 5, DateTime? seen}) async {
      for (var i = 0; i < minutes * 6; i++) {
        clock = clock.add(const Duration(seconds: 10));
        phonePlace.add(TrackPoint(time: seen ?? clock, lat: here.lat, lon: here.lon, accuracy: 8));
        await tester.pump(const Duration(seconds: 10));
      }
    }

    testWidgets('my place stays new as long as Android sees me there', (tester) async {
      await openPisteMap(tester);
      await repeat(tester);
      expect(surface(tester).scene.me, isNotNull);
      expect(surface(tester).meIsOld, isFalse);
    });

    testWidgets('it gets old when Android only repeats what it saw before', (tester) async {
      await openPisteMap(tester);
      final seen = clock;
      await repeat(tester, minutes: 1, seen: seen);
      expect(surface(tester).meIsOld, isFalse);
      await repeat(tester, seen: seen);
      expect(surface(tester).meIsOld, isTrue);
      expect(surface(tester).scene.me, isNotNull);
      await repeat(tester, minutes: 1);
      expect(surface(tester).meIsOld, isFalse);
    });

    testWidgets('an older place never takes the place of a newer one', (tester) async {
      await openPisteMap(tester);
      await repeat(tester, minutes: 1);
      final me = surface(tester).scene.scene.me;
      expect(me, isNotNull);
      // The phone was put away and taken out again: Android first says what it last knew.
      phonePlace.add(
        TrackPoint(
          time: clock.subtract(const Duration(hours: 1)),
          lat: before.lat,
          lon: before.lon,
          accuracy: 8,
        ),
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.settle();
      final shown = surface(tester);
      expect((shown.scene.scene.me, shown.meIsOld), (me, false));
    });

    testWidgets('unless the newer one had a time from the future', (tester) async {
      await openPisteMap(tester);
      await repeat(tester, minutes: 1, seen: clock.add(const Duration(hours: 1)));
      phonePlace.add(TrackPoint(time: clock, lat: before.lat, lon: before.lon, accuracy: 8));
      await tester.pump(const Duration(seconds: 3));
      await tester.settle();
      expect(surface(tester).scene.scene.me?.lat, before.lat);
    });
  });
}
