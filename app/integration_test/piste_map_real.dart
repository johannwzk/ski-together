/// The real app with two things added: it asks the computer it is tested from for the map data,
/// so that a piste map can be tried before it is published, and it tells in the log what the
/// piste map shows. The resort's file is loaded from the resort, as on any phone.
/// Started by piste_map_real.py.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/main.dart' as app;
import 'package:skitogether/map/map_repository.dart';
import 'package:skitogether/ui/app.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/pistemap/piste_map_surface.dart';
import 'package:ski_core/ski_core.dart';

void _say(String what, Object? value) => debugPrint('PROBE $what ${jsonEncode(value)}');

class _TestData extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (url, _, _) {
          if (url.host == mapDataBase.host) return Socket.startConnect('10.0.2.2', 8780);
          if (url.scheme != 'https') return Socket.startConnect(url.host, url.port);
          _say('connects', url.host);
          return SecureSocket.startConnect(url.host, url.port, context: context);
        };
}

Future<void> main() async {
  HttpOverrides.global = _TestData();
  await app.main();
  PisteMapController? maps;
  final said = <String, String>{};
  void tell(String what, Object? value) {
    final text = jsonEncode(value);
    if (said[what] == text) return;
    said[what] = text;
    _say(what, value);
  }

  void tellState() {
    final view = maps!.view.value;
    tell('state', {
      'here': view.here?.id,
      'progress': view.progress == null ? null : (view.progress! * 20).floor() * 5,
      'preparing': view.preparing,
      'problem': view.problem?.name,
      'picture': view.picture?.width,
      'pairs': view.picture?.panorama?.lines.length,
    });
  }

  SkiMapController? below;
  // What the normal map answers when it is asked where the phone is.
  Timer.periodic(const Duration(seconds: 2), (_) async {
    final watch = Stopwatch()..start();
    final at = await below?.myLocation();
    tell('phone', {
      'at': at == null ? null : [_short(at.lat), _short(at.lon)],
      'slow': watch.elapsed.inSeconds,
    });
  });

  Timer.periodic(const Duration(milliseconds: 400), (_) {
    PisteMapSurfaceState? surface;
    void look(Element element) {
      if (element.widget case final SkiApp skiApp when maps == null) {
        maps = skiApp.services.pisteMaps;
        maps!.view.addListener(tellState);
        tellState();
      }
      if (element.widget case SkiMapView(:final controller, :final nativeLocation)) {
        below = controller;
        tell('native', nativeLocation);
      }
      if (element case StatefulElement(state: final PisteMapSurfaceState found)) surface = found;
      element.visitChildren(look);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(look);
    final now = surface;
    final box = now?.context.findRenderObject() as RenderBox?;
    if (now == null || box == null || !box.hasSize) return tell('view', null);
    final pixels = MediaQuery.devicePixelRatioOf(now.context);
    Offset at(double x) => box.localToGlobal(now.whereIs(PicturePoint(x, 0))) * pixels;
    final left = at(0);
    tell('view', [
      for (final v in [left.dx, left.dy, at(1).dx - left.dx]) (v * 100).round() / 100,
    ]);
    Object? place(PicturePlace? p) =>
        p == null ? null : [_short(p.at.x), _short(p.at.y), p.on, _short(p.errorWidths)];
    tell('me', place(now.widget.scene.me));
    final real = now.widget.scene.scene.me;
    tell('real', real == null ? null : [_short(real.lat), _short(real.lon)]);
    tell('people', {for (final (who, where) in now.widget.scene.people) who.name: place(where)});
  });
}

double _short(double v) => (v * 1e5).round() / 1e5;
