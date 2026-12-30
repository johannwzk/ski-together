/// The app itself, telling the log about every touch and every drawn frame.
library;

import 'dart:ui' show FramePhase;

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skitogether/bootstrap.dart';
import 'package:skitogether/ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GestureBinding.instance.pointerRouter.addGlobalRoute((e) {
    if (e is PointerDownEvent || e is PointerUpEvent) {
      print('PROBE ${e is PointerDownEvent ? 'down' : 'up'} ${e.position.dx} ${e.position.dy}');
    }
  });
  SchedulerBinding.instance.addTimingsCallback((frames) {
    double ms(Duration d) => d.inMicroseconds / 1000;
    for (final f in frames) {
      print(
        'PROBE frame ${f.timestampInMicroseconds(FramePhase.vsyncStart)} '
        '${ms(f.buildDuration)} ${ms(f.rasterDuration)} ${ms(f.totalSpan)}',
      );
    }
  });
  final services = await createServices();
  final settings = services.settings;
  await settings.update(settings.settings.value.copyWith(onboardingDone: true));
  runApp(SkiApp(services: services));
}
