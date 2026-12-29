import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/avatar.dart';
import '../theme/colors.dart';
import 'map_scene.dart';
import 'map_tag.dart';
import 'place_sign.dart';

/// Pixels per logical pixel of all images drawn for the map.
const mapIconScale = 3.0;

Future<Uint8List> _png(Size size, void Function(Canvas canvas) paint) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(mapIconScale);
  paint(canvas);
  final picture = recorder.endRecording();
  final image = await picture.toImage(
    (size.width * mapIconScale).round(),
    (size.height * mapIconScale).round(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  image.dispose();
  return data!.buffer.asUint8List();
}

/// White chevron pointing right, which is "along the line" for the map.
Future<Uint8List> arrowIcon() => _png(
  const Size(12, 12),
  (canvas) => canvas.drawPath(
    Path()
      ..moveTo(4.2, 2.6)
      ..lineTo(8, 6)
      ..lineTo(4.2, 9.4),
    Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  ),
);

/// A pin in signal yellow with a flag, its tip at the bottom centre.
Future<Uint8List> meetIcon() => _png(const Size(44, 54), (canvas) {
  final pin = Path()
    ..moveTo(22, 52)
    ..cubicTo(18, 44, 4, 34, 4, 21)
    ..arcToPoint(const Offset(40, 21), radius: const Radius.circular(18))
    ..cubicTo(40, 34, 26, 44, 22, 52)
    ..close();
  canvas
    ..drawPath(
      pin,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeJoin = StrokeJoin.round,
    )
    ..drawPath(pin, Paint()..color = SkiColors.onGo);
  final flag = Paint()..color = SkiColors.go;
  canvas
    ..drawRRect(RRect.fromLTRBR(15, 11, 18, 32, const Radius.circular(1.5)), flag)
    ..drawPath(
      Path()
        ..moveTo(19, 12)
        ..lineTo(32, 17)
        ..lineTo(19, 22)
        ..close(),
      flag,
    );
});

Future<Uint8List> placeSign(PlaceKind kind, {required bool dark}) =>
    _png(placeSignSize, (canvas) => paintPlaceSign(canvas, kind, dark: dark));

Future<Uint8List> tagIcon(MapTag tag) => _png(tag.size, tag.paint);

/// A friend's circle with initials; grey with a coloured rim when old, hollow
/// when they are only thought to be there.
Future<Uint8List> personIcon(MapPerson person, {required bool dark}) =>
    _png(const Size(42, 42), (canvas) {
      const centre = Offset(21, 21);
      final own = memberColor(person.color);
      final ground = dark ? const Color(0xFF0B1217) : Colors.white;
      final fill = person.guessed
          ? ground
          : person.old
          ? (dark ? const Color(0xFF3B4A55) : const Color(0xFFDBE2E7))
          : own;
      final rim = person.guessed || person.old;
      final ink = rim ? (dark ? Colors.white : const Color(0xFF0E1A24)) : inkOn(fill);
      canvas
        ..drawCircle(centre, 20.5, Paint()..color = ground)
        ..drawCircle(centre, 17.5, Paint()..color = own)
        ..drawCircle(centre, rim ? 14 : 17.5, Paint()..color = fill);
      final text = TextPainter(
        text: TextSpan(
          text: initialsOf(person.name),
          style: TextStyle(
            fontFamily: 'Barlow',
            fontWeight: FontWeight.w700,
            fontSize: 16,
            height: 1,
            color: ink,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final shrink = math.min(1.0, 28 / text.width);
      canvas
        ..translate(centre.dx, centre.dy)
        ..scale(shrink);
      text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
    });
