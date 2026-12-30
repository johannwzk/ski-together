import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../../app_api.dart';
import '../../common/app_mark.dart';
import '../../format.dart';
import '../../map/map_camera.dart';
import '../../strings.dart';
import '../../theme/colors.dart';
import '../../theme/map_colors.dart';
import '../../theme/theme.dart';

/// A track or lift that is further from every lift and piste is not skiing.
const _nearM = 400.0;

/// The lines of a day that belong to skiing: rides on lifts and runs, from the first lift
/// on. The way from home, breaks and the way back never get into a picture that is sent.
typedef SkiLines = ({List<List<GeoPoint>> lifts, List<List<GeoPoint>> runs});

SkiLines skiLines(SessionDetail day, SkiMap map) {
  final first = day.segments.indexWhere((s) => s.kind == SegmentKind.lift);
  final skiing = [
    for (final s in day.segments.skip(math.max(0, first)))
      if (s.kind != SegmentKind.rest) s,
  ];
  final known = [for (final l in map.lifts) l.line, for (final p in map.pistes) p.line];
  final grid = LineGrid(known);
  bool near(GeoPoint p) => grid.near(p, _nearM).any((i) {
    final on = projectOnLine(p, known[i]);
    return on != null && on.distanceM <= _nearM;
  });

  SkiLines lines(bool Function(GeoPoint) keep) {
    final SkiLines out = (lifts: [], runs: []);
    for (final s in skiing) {
      final into = s.kind == SegmentKind.lift ? out.lifts : out.runs;
      var piece = <GeoPoint>[];
      for (final p in thinTrack(day.points.sublist(s.startIndex, s.endIndex + 1), 8)) {
        if (keep(p)) {
          piece.add(p);
        } else {
          if (piece.length > 1) into.add(piece);
          piece = [];
        }
      }
      if (piece.length > 1) into.add(piece);
    }
    return out;
  }

  final onMap = lines(near);
  // No ski map of this place: then the first lift and the last run have to do.
  return onMap.runs.isEmpty ? lines((_) => true) : onMap;
}

/// The day as one picture to send to friends. The same by day and by night.
class RecapPicture extends CustomPainter {
  RecapPicture({
    required this.day,
    required this.map,
    required this.lines,
    required this.fmt,
    this.simple = false,
  });

  final SessionSummary day;
  final SkiMap map;
  final SkiLines lines;
  final Fmt fmt;

  /// Only the distance and the top speed.
  final bool simple;

  /// Upright, the way messengers show it large.
  static const size = Size(1080, 1350);

  static const _sky = Color(0xFF12324D), _ground = Color(0xFF0B1F31);
  static const _soft = Color(0xFFBCCDDA);
  static const _margin = 72.0;
  static const _map = Rect.fromLTRB(0, 232, 1080, 1030);

  Future<Uint8List> png() async {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder), size);
    final picture = recorder.endRecording();
    final image = await picture.toImage(size.width.toInt(), size.height.toInt());
    picture.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / RecapPicture.size.width);
    final all = Offset.zero & RecapPicture.size;
    canvas
      ..clipRect(all)
      ..drawRect(all, Paint()..color = _sky);
    _paintMap(canvas);
    _fade(canvas, Rect.fromLTRB(0, 0, all.right, _map.top), 90, down: true);
    _fade(canvas, Rect.fromLTRB(0, _map.bottom, all.right, all.bottom), 90, down: false);
    _paintTitle(canvas);
    _paintNumbers(canvas);
    _paintFooter(canvas);
  }

  /// Solid behind the text, with the map running out softly beside it.
  void _fade(Canvas canvas, Rect solid, double length, {required bool down}) {
    final soft = down
        ? Rect.fromLTWH(0, solid.bottom, solid.width, length)
        : Rect.fromLTWH(0, solid.top - length, solid.width, length);
    canvas
      ..drawRect(solid, Paint()..color = _sky)
      ..drawRect(
        soft,
        Paint()
          ..shader = LinearGradient(
            begin: down ? Alignment.topCenter : Alignment.bottomCenter,
            end: down ? Alignment.bottomCenter : Alignment.topCenter,
            colors: [_sky, _sky.withValues(alpha: 0)],
          ).createShader(soft),
      );
  }

  void _paintMap(Canvas canvas) {
    final own = [...lines.lifts, ...lines.runs];
    if (own.isEmpty) return;
    final camera = MapCamera.fit(
      [for (final l in own) ...l],
      _map.size,
      padding: const EdgeInsets.symmetric(horizontal: 110, vertical: 100),
      maxZoom: 16,
    );
    Path path(List<GeoPoint> line) =>
        Path()
          ..addPolygon([for (final p in line) camera.project(p, _map.size) + _map.topLeft], false);
    Paint line(Color color, double width) => Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas
      ..save()
      ..clipRect(_map);
    for (final p in map.pistes) {
      final color = Color.lerp(_sky, difficultyColor(p.difficulty, dark: true), 0.5)!;
      if (p.isArea) {
        canvas.drawPath(path(p.line)..close(), Paint()..color = color.withValues(alpha: 0.35));
      } else {
        canvas.drawPath(path(p.line), line(color, 7));
      }
    }
    final wire = line(Color.lerp(_sky, Colors.white, 0.4)!, 2.5);
    for (final l in map.lifts) {
      canvas.drawPath(path(l.line), wire);
    }
    final lifts = [for (final l in lines.lifts) path(l)],
        runs = [for (final r in lines.runs) path(r)];
    for (final p in lifts) {
      canvas.drawPath(p, line(_ground, 13));
    }
    for (final p in lifts) {
      canvas.drawPath(p, line(Colors.white, 5));
    }
    for (final p in runs) {
      canvas.drawPath(p, line(_ground, 19));
    }
    for (final p in runs) {
      canvas.drawPath(p, line(SkiColors.go, 10));
    }
    canvas.restore();
  }

  void _paintTitle(Canvas canvas) {
    final title = dayTitle(day), area = day.areaName;
    final room = size.width - 2 * _margin;
    var style = const TextStyle(
      fontFamily: 'Barlow',
      fontSize: 80,
      height: 1.1,
      fontWeight: FontWeight.w700,
      color: Colors.white,
    );
    final full = _text(TextSpan(text: title, style: style));
    if (full.width > room) {
      style = style.copyWith(fontSize: math.max(54, 80 * room / full.width - 1));
    }
    full.dispose();
    final head = _text(
      TextSpan(text: title, style: style),
      maxWidth: room,
    );
    final below = _text(
      TextSpan(
        text: [if (area != null && area != title) area, fmt.date(day.start)].join('  ·  '),
        style: const TextStyle(
          fontFamily: 'Barlow',
          fontSize: 40,
          height: 1.2,
          fontWeight: FontWeight.w500,
          color: _soft,
        ),
      ),
      maxWidth: room,
    );
    head.paint(canvas, const Offset(_margin, 66));
    below.paint(canvas, Offset(_margin, 66 + head.height + 6));
    head.dispose();
    below.dispose();
  }

  void _paintNumbers(Canvas canvas) {
    final s = day.stats;
    final numbers = [
      if (!simple) ...[(S.descentLabel, fmt.ele(s.descentM)), (S.runs, fmt.count(s.runCount))],
      (S.skiDistance, fmt.far(s.skiDistanceM)),
      if (s.maxSpeed != null) (S.maxSpeed, fmt.speed(s.maxSpeed)),
    ];
    List<TextPainter> values(double size) => [
      for (final (_, m) in numbers)
        _text(
          TextSpan(
            text: m.value,
            style: SkiText.digits(size, color: Colors.white),
            children: [
              if (m.unit.isNotEmpty)
                TextSpan(
                  text: '\u2009${m.unit}',
                  style: SkiText.digits(size * 0.46, color: _soft),
                ),
            ],
          ),
        ),
    ];
    final labels = [
      for (final (label, _) in numbers)
        _text(
          TextSpan(
            text: label,
            style: const TextStyle(
              fontFamily: 'Barlow',
              fontSize: 34,
              height: 1.2,
              fontWeight: FontWeight.w500,
              color: _soft,
            ),
          ),
          maxWidth: 280,
        ),
    ];
    final room = size.width - 2 * _margin;
    double wide(List<TextPainter> all) =>
        [for (final (i, v) in all.indexed) math.max(v.width, labels[i].width)]
            .reduce((a, b) => a + b);
    var digits = 116.0;
    var painted = values(digits);
    while (wide(painted) + 36 * (numbers.length - 1) > room && digits > 64) {
      for (final p in painted) {
        p.dispose();
      }
      painted = values(digits -= 4);
    }
    // All the same distance apart, however long each number is.
    final gap = numbers.length < 3 ? 120.0 : (room - wide(painted)) / (numbers.length - 1);
    var x = _margin;
    const line = 1140.0;
    for (final (i, value) in painted.indexed) {
      final base = value.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      value.paint(canvas, Offset(x, line - base));
      labels[i].paint(canvas, Offset(x, line + 14));
      x += math.max(value.width, labels[i].width) + gap;
      value.dispose();
      labels[i].dispose();
    }
  }

  void _paintFooter(Canvas canvas) {
    const middle = 1276.0;
    canvas
      ..save()
      ..translate(_margin, middle - 24);
    const AppMarkPainter(Colors.white).paint(canvas, const Size.square(48));
    canvas.restore();
    TextPainter small(String text, double size, Color color) => _text(
      TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Barlow',
          fontSize: size,
          height: 1.2,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
    final name = small(S.appName, 34, Colors.white);
    name.paint(canvas, Offset(_margin + 62, middle - name.height / 2));
    final credit = small('© OpenStreetMap', 24, _soft);
    if (!map.isEmpty) {
      credit.paint(canvas, Offset(size.width - _margin - credit.width, middle - credit.height / 2));
    }
    name.dispose();
    credit.dispose();
  }

  static TextPainter _text(TextSpan text, {double maxWidth = double.infinity}) =>
      TextPainter(text: text, textDirection: TextDirection.ltr, maxLines: 1, ellipsis: '…')
        ..layout(maxWidth: maxWidth);

  @override
  bool shouldRepaint(RecapPicture old) =>
      old.day != day || old.map != map || old.lines != lines || old.simple != simple;
}
