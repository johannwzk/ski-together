import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../map/map_icons.dart';
import '../map/place_sign.dart';
import '../theme/colors.dart';
import '../together/meet_title.dart';
import 'picture_camera.dart';
import 'picture_scene.dart';
import 'picture_tiles.dart';

/// The picture itself.
class TilePainter extends CustomPainter {
  TilePainter(this.tiles, this.camera, this.pixelRatio)
    : super(repaint: Listenable.merge([tiles, camera]));

  final PictureTiles tiles;
  final ValueListenable<PictureCamera?> camera;
  final double pixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    final camera = this.camera.value;
    if (camera == null) return;
    canvas
      ..clipRect(Offset.zero & size)
      // Tiles at the edge reach beyond the picture, where they are empty.
      ..clipRect(
        camera.project(const PicturePoint(0, 0), size) &
            Size(camera.widthPx, camera.widthPx * tiles.picture.ratio),
      );
    final paint = Paint()
      ..isAntiAlias = false
      ..filterQuality = FilterQuality.medium;
    // On whole pixels, or a line would be seen between two tiles.
    double whole(double px) => (px * pixelRatio).round() / pixelRatio;
    for (final level in tiles.levelsFor(camera.widthPx, pixelRatio)) {
      for (final id in tiles.visible(level, camera, size)) {
        final image = tiles[id];
        if (image == null) continue;
        final place = tiles.placeOf(id);
        final from = camera.project(PicturePoint(place.left, place.top), size);
        final to = camera.project(PicturePoint(place.right, place.bottom), size);
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          Rect.fromLTRB(whole(from.dx), whole(from.dy), whole(to.dx), whole(to.dy)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(TilePainter old) =>
      old.tiles != tiles || old.camera != camera || old.pixelRatio != pixelRatio;
}

/// Further out there would be more dots than picture.
bool showsJunctions(PictureCamera camera) => camera.widthPx >= 1300;

/// Everything on top of it. The picture is colourful: all that is drawn here has a white and
/// a dark rim.
class PicturePainter extends CustomPainter {
  PicturePainter({
    required this.scene,
    required this.camera,
    required this.meIsOld,
    required this.dark,
    required this.colors,
  }) : super(repaint: camera);

  final PictureScene scene;
  final ValueListenable<PictureCamera?> camera;
  final bool meIsOld;
  final bool dark;
  final SkiColors colors;

  static const _ink = SkiColors.onGo;

  /// In widths of the picture, moved and scaled with the camera.
  late final _paths = [
    for (final course in scene.courses) (track: course.track, path: _pathOf(course.parts)),
  ];

  static Path _pathOf(List<List<PicturePoint>> parts) {
    final path = Path();
    for (final part in parts) {
      path.addPolygon([for (final p in part) Offset(p.x, p.y)], false);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final camera = this.camera.value;
    if (camera == null) return;
    canvas.clipRect(Offset.zero & size);
    _lines(canvas, camera, size);
    Offset at(PicturePlace p) => camera.project(p.at, size);
    void about(PicturePlace p, Color color) {
      if (p.on == null) _about(canvas, at(p), p.errorWidths * camera.widthPx, color);
    }

    if (showsJunctions(camera)) {
      for (final (_, place) in scene.junctions) {
        final centre = camera.project(place, size);
        canvas
          ..drawCircle(centre, 5.5, Paint()..color = _ink)
          ..drawCircle(centre, 4, Paint()..color = Colors.white);
      }
    }
    for (final (own, place) in scene.ownPlaces) {
      final centre = at(place);
      about(place, SkiColors.go);
      _at(
        canvas,
        centre - placeSignSize.center(Offset.zero),
        (canvas) => paintOwnPlaceSign(canvas, dark: dark),
      );
      _label(canvas, centre + const Offset(0, 16), meetTitle(own.label));
    }
    for (final spot in scene.spots) {
      about(spot, SkiColors.go);
      canvas
        ..drawCircle(at(spot), 13, Paint()..color = _ink)
        ..drawCircle(at(spot), 9, Paint()..color = SkiColors.go);
    }
    if (scene.marked case final marked?) {
      about(marked, SkiColors.go);
      _ring(canvas, at(marked));
    }
    if (scene.meet case final meet?) {
      about(meet, SkiColors.go);
      final tip = at(meet);
      _at(canvas, tip - const Offset(22, 52), paintMeetPin);
      _label(canvas, tip + const Offset(0, 3), scene.scene.meetLabel);
    }
    for (final (person, place) in scene.people) {
      final centre = at(place);
      about(place, memberColor(person.color));
      canvas.drawCircle(centre, 22, Paint()..color = _ink);
      _at(
        canvas,
        centre - personSize.center(Offset.zero),
        (canvas) => paintPerson(canvas, person, dark: dark),
      );
      _label(canvas, centre + const Offset(0, 24), person.note ?? person.name);
    }
    if (scene.me case final me?) {
      final color = memberColor(scene.scene.meColor);
      about(me, color);
      _me(canvas, at(me), meIsOld ? Color.lerp(color, Colors.grey, 0.7)! : color);
    }
  }

  void _lines(Canvas canvas, PictureCamera camera, Size size) {
    if (_paths.isEmpty) return;
    final start = camera.project(const PicturePoint(0, 0), size);
    canvas
      ..save()
      ..translate(start.dx, start.dy)
      ..scale(camera.widthPx);
    void line(Path path, Color color, double px) => canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = px / camera.widthPx
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    for (final (:track, :path) in _paths) {
      // What was tapped stays readable below.
      if (track == null) line(path, SkiColors.go.withValues(alpha: 0.6), 15);
    }
    for (final (:track, :path) in _paths) {
      if (track != null) line(path, track.casing, 8 * math.max(0.7, track.width));
    }
    for (final (:track, :path) in _paths) {
      if (track != null) line(path, track.color, 5 * math.max(0.7, track.width));
    }
    canvas.restore();
  }

  void _at(Canvas canvas, Offset corner, void Function(Canvas canvas) paint) {
    canvas
      ..save()
      ..translate(corner.dx, corner.dy);
    paint(canvas);
    canvas.restore();
  }

  /// Somewhere around here: beside the lifts and pistes a place is only known roughly.
  void _about(Canvas canvas, Offset centre, double radius, Color color) {
    canvas
      ..drawCircle(centre, radius, Paint()..color = color.withValues(alpha: 0.22))
      ..drawCircle(
        centre,
        radius,
        Paint()
          ..color = _ink.withValues(alpha: 0.6)
          ..style = PaintingStyle.stroke,
      );
  }

  void _ring(Canvas canvas, Offset centre) {
    void ring(Color color, double px) => canvas.drawCircle(
      centre,
      24,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = px,
    );
    ring(_ink, 9);
    ring(SkiColors.go, 6);
  }

  void _me(Canvas canvas, Offset centre, Color color) {
    canvas
      ..drawCircle(centre, 17, Paint()..color = _ink)
      ..drawCircle(centre, 15.5, Paint()..color = Colors.white)
      ..drawCircle(centre, 11, Paint()..color = color);
  }

  final _texts = <String, TextPainter>{};

  void _label(Canvas canvas, Offset top, String text) {
    if (text.isEmpty) return;
    final painter = _texts[text] ??= TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Barlow',
          fontWeight: FontWeight.w600,
          fontSize: 14,
          height: 1.15,
          color: colors.ink,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 160);
    final box = RRect.fromRectAndRadius(
      Rect.fromLTWH(top.dx - painter.width / 2 - 6, top.dy, painter.width + 12, painter.height + 4),
      const Radius.circular(6),
    );
    canvas
      ..drawRRect(box, Paint()..color = colors.surface)
      ..drawRRect(
        box,
        Paint()
          ..color = colors.line
          ..style = PaintingStyle.stroke,
      );
    painter.paint(canvas, top + Offset(-painter.width / 2, 2));
  }

  @override
  bool shouldRepaint(PicturePainter old) =>
      old.scene != scene || old.meIsOld != meIsOld || old.dark != dark || old.camera != camera;
}
