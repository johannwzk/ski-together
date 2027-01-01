import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/map/crowds.dart';
import 'package:skitogether/ui/map/map_camera.dart';
import 'package:skitogether/ui/map/map_hit.dart';
import 'package:skitogether/ui/map/map_icons.dart';
import 'package:skitogether/ui/map/map_people.dart';
import 'package:skitogether/ui/map/map_scene.dart';
import 'package:skitogether/ui/map/place_sign.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/theme/colors.dart';
import 'package:skitogether/ui/theme/map_colors.dart';

/// Stands in for MapLibre in tests: same data, same camera, plain lines.
class PaintedMap extends StatefulWidget {
  const PaintedMap({super.key, required this.view});

  final SkiMapView view;

  @override
  State<PaintedMap> createState() => PaintedMapState();
}

class PaintedMapState extends State<PaintedMap> implements MapMover {
  MapCamera? _camera;
  Size _size = Size.zero;

  /// Where on the screen a place is drawn.
  Offset whereIs(GeoPoint at) => _camera!.project(at, _size);

  double get metersPerPixel => _camera!.metersPerPixel;

  final _crowds = CrowdKeeper();

  /// Who is drawn alone, and who together.
  Markers get markers => _crowds.arrange(widget.view.people.value, whereIs);

  void _onPeople() => setState(() {});

  /// What a tap there means.
  MapHit? hitAt(Offset at) {
    final camera = _camera!;
    final near = MapCamera(camera.center, math.max(camera.zoom, partingZoom));
    final person = markers.hitAt(at, whereIs, near: (p) => near.project(p, _size));
    if (person != null) return person;
    final reachM = camera.metersPerPixel * fingerPx;
    return hitTest(widget.view.scene, camera.unproject(at, _size), reachM, zoom: camera.zoom);
  }

  @override
  void initState() {
    super.initState();
    widget.view.controller?.attach(this);
    widget.view.people.addListener(_onPeople);
  }

  @override
  void dispose() {
    widget.view.controller?.detach(this);
    widget.view.people.removeListener(_onPeople);
    super.dispose();
  }

  @override
  void fit(List<GeoPoint> points, EdgeInsets padding, double maxZoom) =>
      setState(() => _camera = MapCamera.fit(points, _size, padding: padding, maxZoom: maxZoom));

  @override
  void moveTo(GeoPoint point, double minZoom) => setState(
    () => _camera = MapCamera.fit([point], _size, padding: widget.view.padding, maxZoom: minZoom),
  );

  @override
  void keepInView(GeoPoint point, EdgeInsets padding) {
    final camera = _camera;
    if (camera == null || camera.shows(point, _size, padding: padding)) return;
    setState(() => _camera = MapCamera.fit([point], _size, padding: padding, maxZoom: camera.zoom));
  }

  @override
  double? pixelsPerMetre(GeoPoint at) => _camera?.pixelsPerMetre(at, _size);

  @override
  Future<GeoPoint?> myLocation() async => null;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _size = box.biggest;
      final view = widget.view;
      final camera = _camera ??= MapCamera.fit(view.initialFit, _size, padding: view.padding);
      WidgetsBinding.instance.addPostFrameCallback((_) => view.controller?.camera.value = camera);
      return GestureDetector(
        // Like the native map, which then takes every drag for itself.
        onHorizontalDragUpdate: view.keepsDrags ? (_) {} : null,
        onTapUp: (d) => view.onTap?.call(hitAt(d.localPosition)),
        onLongPressStart: (d) => view.onLongPress?.call(
          camera.unproject(d.localPosition, _size),
          camera.metersPerPixel * fingerPx,
        ),
        child: CustomPaint(
          size: _size,
          painter: _MapPainter(
            view.scene,
            markers,
            camera,
            dark: context.isDark,
            faded: view.faded,
          ),
        ),
      );
    },
  );
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.scene, this.markers, this.camera, {required this.dark, required this.faded});

  final MapScene scene;
  final Markers markers;
  final MapCamera camera;
  final bool dark;
  final bool faded;

  @override
  void paint(Canvas canvas, Size size) {
    void line(List<GeoPoint> points, Color color, double width) => canvas.drawPath(
      Path()..addPolygon([for (final p in points) camera.project(p, size)], false),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    void label(Offset top, String text) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontFamily: 'Barlow',
            fontWeight: FontWeight.w600,
            fontSize: 13,
            color: dark ? const Color(0xFFFFFFFF) : const Color(0xFF0E1A24),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(canvas, top - Offset(painter.width / 2, 0));
    }

    canvas
      ..clipRect(Offset.zero & size)
      ..drawColor(dark ? const Color(0xFF18232B) : const Color(0xFFF1F5F8), BlendMode.src);
    for (final h in scene.highlight) {
      line(h, SkiColors.go, 16);
    }
    for (final p in scene.skiMap.pistes) {
      if (!faded && !isHarder(p, scene.hardest)) {
        line(p.line, difficultyCasing(p.difficulty, dark: dark), 7);
      }
    }
    Color set(Color color) => faded ? color.withValues(alpha: 0.45) : color;
    final thin = faded ? 0.6 : 1.0;
    for (final p in scene.skiMap.pistes) {
      final color = difficultyColor(p.difficulty, dark: dark);
      line(
        p.line,
        isHarder(p, scene.hardest) ? color.withValues(alpha: 0.25) : set(color),
        4.5 * thin,
      );
    }
    for (final l in scene.skiMap.lifts) {
      line(l.line, set(dark ? const Color(0xFFE8EFF3) : const Color(0xFF0E1A24)), 2.4 * thin);
    }
    for (final t in scene.track) {
      line(t.points, t.casing, 6 * t.width);
    }
    for (final t in scene.track) {
      line(t.points, t.color, 3.5 * t.width);
    }
    void ring(GeoPoint at, double radius, Color fill, Color edge, double width) {
      final o = camera.project(at, size);
      canvas
        ..drawCircle(o, radius + width / 2, Paint()..color = edge)
        ..drawCircle(o, radius - width / 2, Paint()..color = fill);
    }

    if (camera.zoom >= junctionsMinZoom) {
      final (fill, edge) = dark ? (0xFF18232B, 0xFFE8EFF3) : (0xFFFFFFFF, 0xFF0E1A24);
      for (final j in scene.junctions) {
        ring(j.at, 4, Color(fill), Color(edge), 2);
      }
    }
    for (final p in scene.skiMap.places) {
      if (camera.zoom < placesMinZoom || p.kind == PlaceKind.toilets) continue;
      final corner = camera.project(p.point, size) - placeSignSize.center(Offset.zero);
      canvas
        ..save()
        ..translate(corner.dx, corner.dy);
      paintPlaceSign(canvas, p.kind, dark: dark);
      canvas.restore();
    }
    for (final own in scene.ownPlaces) {
      final corner = camera.project(own.at, size) - placeSignSize.center(Offset.zero);
      canvas
        ..save()
        ..translate(corner.dx, corner.dy);
      paintOwnPlaceSign(canvas, dark: dark);
      canvas.restore();
    }
    void at(Offset corner, void Function(Canvas canvas) paint) {
      canvas
        ..save()
        ..translate(corner.dx, corner.dy);
      paint(canvas);
      canvas.restore();
    }

    Offset project(GeoPoint at) => camera.project(at, size);
    for (final p in markers.trails) {
      final seen = paintTrail(canvas, p, project, dark: dark);
      if (seen != null && camera.zoom >= 12 && markers.isAlone(p)) {
        label(seen + const Offset(0, 10), p.seen ?? '');
      }
    }

    void person(MapPerson p) {
      paintPersonAt(canvas, p, project, dark: dark);
      if (camera.zoom < 12) return;
      label(project(p.at) + const Offset(0, 21), p.note ?? p.name);
    }

    if (scene.me case final me?) {
      ring(me, 10, memberColor(scene.meColor), const Color(0xFFFFFFFF), 4);
    }
    markers.single.forEach(person);
    for (final c in markers.crowds) {
      final corner = camera.project(c.at, size) - crowdSize(c.circles).bottomCenter(Offset.zero);
      at(corner, (canvas) => paintCrowd(canvas, c, dark: dark));
    }
    markers.standOut.forEach(person);
    for (final spot in scene.spots) {
      ring(spot, 11, SkiColors.go, SkiColors.onGo, 4);
    }
    if (scene.meet case final meet?) {
      at(camera.project(meet, size) - const Offset(22, 52), paintMeetPin);
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.scene != scene || old.markers != markers || old.camera != camera;
}
