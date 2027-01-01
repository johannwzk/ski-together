import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:skitogether/ui/app.dart';
import 'package:skitogether/ui/clock.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/language.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/recording/record_controls.dart';
import 'package:skitogether/ui/route/route_tools.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/meeting.dart';

import 'painted_map.dart';

/// Size of a Galaxy A55 in logical pixels, with its status and gesture bars.
const phone = Size(384, 832);

/// A small one.
const smallPhone = Size(360, 640);
const _ratio = 2.8125;
const _bars = FakeViewPadding(top: 32 * _ratio, bottom: 20 * _ratio);

final demoNow = DateTime(2026, 12, 29, 13, 24);

/// Where screenshots go; none are written unless this is set.
final shotDir = Platform.environment['SHOTS'];

/// Pictures in this language instead: "fr".
final _shotLanguage = Platform.environment['SHOTS_LANGUAGE'];

Future<void> loadFonts() async {
  final manifest = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final family in manifest.cast<Map<String, Object?>>()) {
    final loader = FontLoader(family['family']! as String);
    for (final font in (family['fonts']! as List).cast<Map<String, Object?>>()) {
      loader.addFont(rootBundle.load(font['asset']! as String));
    }
    await loader.load();
  }
}

void setUpUi() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadFonts();
    PackageInfo.setMockInitialValues(
      appName: 'Ski Together',
      packageName: 'io.github.johannwzk.skitogether',
      version: '0.1.0',
      buildNumber: '1',
      buildSignature: '',
    );
    SkiMapView.surfaceOverride = (view) => PaintedMap(view: view);
    Meeting.inBackground = false;
    RouteTools.inBackground = false;
  });
  setUp(() => uiNow = () => demoNow);
}

extension UiTester on WidgetTester {
  /// Shows the app on a phone and returns the world behind it. It opens on
  /// "My day"; most tests are about the map and go on there, see [onMap].
  Future<DemoWorld> openApp({
    bool dark = false,
    bool inGroup = true,
    bool recording = true,
    double textScale = 1,
    bool onMap = true,
    bool use24h = true,
    Size size = phone,
    Language speaks = Language.en,
    DateTime? now,
    void Function(DemoWorld world)? prepare,
  }) async {
    view
      ..devicePixelRatio = _ratio
      ..physicalSize = size * _ratio
      ..padding = _bars
      ..viewPadding = _bars;
    platformDispatcher
      // First, since only the other two tell the app that something changed.
      ..alwaysUse24HourFormatTestValue = use24h
      ..localesTestValue = [Locale(_shotLanguage ?? speaks.name)]
      ..platformBrightnessTestValue = dark ? Brightness.dark : Brightness.light
      ..textScaleFactorTestValue = textScale;
    addTearDown(view.reset);
    addTearDown(platformDispatcher.clearAllTestValues);
    final world = DemoWorld(
      now: now ?? demoNow,
      running: false,
      inGroup: inGroup,
      recording: recording,
    );
    if (now != null) uiNow = () => now;
    prepare?.call(world);
    // Not as "demo", so that the badge stays out of the pictures.
    await pumpWidget(
      RepaintBoundary(
        key: _shot,
        child: SkiApp(services: world.services),
      ),
    );
    addTearDown(() async => pumpWidget(const SizedBox()));
    await settle();
    if (onMap && find.text(S.tabTogether).evaluate().isNotEmpty) await tapText(S.tabTogether);
    return world;
  }

  /// Like pumpAndSettle, but does not mind the clocks that never end.
  Future<void> settle() async {
    for (var i = 0; i < 12; i++) {
      await pump(const Duration(milliseconds: 80));
    }
  }

  Future<void> tapText(String text) async {
    await tap(find.text(text).hitTestable().first);
    await settle();
  }

  Future<void> pullUpPanel() async {
    await drag(find.byType(BigButton).hitTestable().first, const Offset(0, -360));
    await settle();
  }

  Future<void> askWhereToMeet() async {
    await tap(find.byTooltip(S.whereToMeet).hitTestable().first);
    await settle();
  }

  Future<void> scrollTo(String text) async {
    await scrollUntilVisible(
      find.text(text),
      200,
      // Text fields and segmented buttons may hold scrollables too.
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axis == Axis.vertical && w.restorationId == null,
          )
          .hitTestable()
          .first,
    );
    await settle();
  }

  Future<void> closeSheet() async {
    state<NavigatorState>(find.byType(Navigator).first).pop();
    await settle();
  }

  Future<void> shoot(String name) async {
    if (shotDir == null) return;
    // Tests draw shadows as black outlines unless told otherwise.
    debugDisableShadows = false;
    renderObject(find.byKey(_shot)).visitChildren(_repaint);
    await pump();
    final boundary = renderObject<RenderRepaintBoundary>(find.byKey(_shot));
    await runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await Directory(shotDir!).create(recursive: true);
      await File('$shotDir/$name.png').writeAsBytes(png!.buffer.asUint8List());
      image.dispose();
    });
    debugDisableShadows = true;
  }
}

const _shot = ValueKey('shot');

void _repaint(RenderObject object) => object
  ..markNeedsPaint()
  ..visitChildren(_repaint);
