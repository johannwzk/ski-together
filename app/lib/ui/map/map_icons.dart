import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/avatar.dart';
import '../common/crown.dart';
import '../theme/colors.dart';
import 'crowds.dart';
import 'map_people.dart';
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
      ..moveTo(4.4, 3)
      ..lineTo(7.8, 6)
      ..lineTo(4.4, 9),
    Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  ),
);

/// A slim arrowhead for lines too thin to hold a chevron.
Future<Uint8List> headIcon(Color color, Color casing) => _png(const Size(12, 12), (canvas) {
  final head = Path()
    ..moveTo(10, 6)
    ..lineTo(2.5, 9.4)
    ..lineTo(4, 6)
    ..lineTo(2.5, 2.6)
    ..close();
  canvas
    ..drawPath(
      head,
      Paint()
        ..color = casing.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..strokeJoin = StrokeJoin.round,
    )
    ..drawPath(head, Paint()..color = color);
});

/// The ground for a piste number of so many letters, like the round signs beside
/// a piste.
Future<Uint8List> signIcon(Color color, Color rim, int letters) {
  final width = 11.0 + 5.5 * letters;
  return _png(Size(width, 17), (canvas) {
    final sign = RRect.fromLTRBR(1, 1, width - 1, 16, const Radius.circular(7.5));
    canvas
      ..drawRRect(sign, Paint()..color = rim)
      ..drawRRect(sign.deflate(1), Paint()..color = color);
  });
}

/// A pin in signal yellow with a flag, its tip at the bottom centre.
Future<Uint8List> meetIcon() => _png(meetPinSize, paintMeetPin);

const meetPinSize = Size(44, 54);

void paintMeetPin(Canvas canvas) {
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
}

Future<Uint8List> placeSign(PlaceKind kind, {required bool dark}) =>
    _png(placeSignSize, (canvas) => paintPlaceSign(canvas, kind, dark: dark));

Future<Uint8List> ownPlaceSign({required bool dark}) =>
    _png(placeSignSize, (canvas) => paintOwnPlaceSign(canvas, dark: dark));

/// A friend's circle with initials; grey with a coloured rim when old, hollow
/// when they are only thought to be there.
Future<Uint8List> personIcon(MapPerson person, {required bool dark}) =>
    _png(personSize, (canvas) => paintPerson(canvas, person, dark: dark));

/// The circle is in the middle, with room for a mark at its corner.
const personSize = Size(58, 58);

void paintPerson(Canvas canvas, MapPerson person, {required bool dark}) {
  final centre = personSize.center(Offset.zero);
  final ground = _ground(dark: dark);
  canvas.drawCircle(centre, _circle + 3, Paint()..color = ground);
  _paintCircle(canvas, centre, person, dark: dark);
  if (!person.urgent) return;
  final corner = centre + const Offset(14, 14);
  canvas
    ..drawCircle(corner, 10.5, Paint()..color = ground)
    ..drawCircle(corner, 8.5, Paint()..color = SkiColors.light.danger);
  _paintText(canvas, corner, '!', size: 15, width: 12, color: Colors.white);
}

/// [person] with the middle of the marker at the place that [project] tells, and also where
/// they go out meanwhile.
void paintPersonAt(Canvas canvas, MapPerson person, Projection project, {required bool dark}) {
  void paint(GeoPoint place, double opacity) {
    final centre = project(place);
    if (centre == null) return;
    final box = (centre - personSize.center(Offset.zero)) & personSize;
    canvas.save();
    if (opacity < 1) {
      canvas.saveLayer(box, Paint()..color = Colors.black.withValues(alpha: opacity));
    }
    canvas.translate(box.left, box.top);
    paintPerson(canvas, person, dark: dark);
    if (opacity < 1) canvas.restore();
    canvas.restore();
  }

  if (person.before case final before?) paint(before, 1 - person.opacity);
  paint(person.at, person.opacity);
}

/// The way of [person] since their last news, as the map style draws it. Tells where that
/// was on the screen.
Offset? paintTrail(Canvas canvas, MapPerson person, Projection project, {required bool dark}) {
  final points = [for (final p in person.trail) ?project(p)];
  if (points.isEmpty) return null;
  final color = memberColor(person.color);
  final ground = _ground(dark: dark);
  final line = Path()..addPolygon(points, false);
  canvas.drawPath(
    line,
    Paint()
      ..color = ground.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );
  final dot = Paint()..color = color;
  for (final part in line.computeMetrics()) {
    for (var at = 0.0; at < part.length; at += 6) {
      canvas.drawCircle(part.getTangentForOffset(at)!.position, 1.6, dot);
    }
  }
  canvas
    ..drawCircle(points.first, 9, Paint()..color = ground)
    ..drawCircle(points.first, 6, Paint()..color = color.withValues(alpha: 0.5));
  return points.first;
}

/// Radius of a person's circle.
const _circle = 17.5;

Color _ground({required bool dark}) => dark ? const Color(0xFF0B1217) : Colors.white;
Color _pale({required bool dark}) => dark ? const Color(0xFF3B4A55) : const Color(0xFFDBE2E7);
Color _ink({required bool dark}) => dark ? Colors.white : const Color(0xFF0E1A24);

void _paintCircle(Canvas canvas, Offset centre, MapPerson person, {required bool dark}) {
  final own = memberColor(person.color);
  final rim = person.guessed || person.old;
  final fill = person.guessed ? _ground(dark: dark) : _pale(dark: dark);
  canvas.drawCircle(centre, _circle, Paint()..color = own);
  if (rim) canvas.drawCircle(centre, _circle - 3.5, Paint()..color = fill);
  _paintText(canvas, centre, initialsOf(person.name), color: rim ? _ink(dark: dark) : inkOn(own));
  if (person.leads) paintCrown(canvas, centre - const Offset(0, _circle - 3), 10);
}

void _paintText(
  Canvas canvas,
  Offset centre,
  String text, {
  double size = 16,
  double width = 28,
  required Color color,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: 'Barlow',
        fontWeight: FontWeight.w700,
        fontSize: size,
        height: 1,
        color: color,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  canvas
    ..save()
    ..translate(centre.dx, centre.dy)
    ..scale(math.min(1, width / painter.width));
  painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
  canvas.restore();
}

/// The circles of everybody in one place side by side, in a sign whose tip points there.
Future<Uint8List> crowdIcon(MapCrowd crowd, {required bool dark}) =>
    _png(crowdSize(crowd.circles), (canvas) => paintCrowd(canvas, crowd, dark: dark));

/// From one circle to the next, which covers a little of it.
const _step = 31.0;
const _signHeight = 41.0, _tip = 9.0, _above = 10.0;

Size crowdSize(int circles) =>
    Size(_signHeight + _step * (circles - 1) + 2, _above + _signHeight + _tip);

/// Its tip is at the bottom centre.
void paintCrowd(Canvas canvas, MapCrowd crowd, {required bool dark}) {
  final size = crowdSize(crowd.circles);
  final ground = Paint()..color = _ground(dark: dark);
  final middle = size.width / 2;
  const bottom = _above + _signHeight;
  final sign = Path.combine(
    PathOperation.union,
    Path()..addRRect(
      RRect.fromLTRBR(1, _above, size.width - 1, bottom, const Radius.circular(_signHeight / 2)),
    ),
    Path()
      ..moveTo(middle - 9, bottom - 3)
      ..lineTo(middle, size.height - 1)
      ..lineTo(middle + 9, bottom - 3)
      ..close(),
  );
  canvas
    ..drawPath(sign, ground)
    ..drawPath(
      sign,
      Paint()
        ..color = _ink(dark: dark).withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );
  for (var i = 0; i < crowd.circles; i++) {
    final centre = Offset(1 + _signHeight / 2 + _step * i, _above + _signHeight / 2);
    if (i > 0) canvas.drawCircle(centre, _circle + 2, ground);
    if (i < crowd.shown.length) {
      _paintCircle(canvas, centre, crowd.shown[i], dark: dark);
    } else {
      canvas.drawCircle(centre, _circle, Paint()..color = _pale(dark: dark));
      _paintText(canvas, centre, '+${crowd.more}', color: _ink(dark: dark));
    }
  }
}
