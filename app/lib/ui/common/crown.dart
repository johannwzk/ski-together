import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';

/// Width of a crown for a height of 1.
const _wide = 1.45;

/// The sign of who leads a group, standing on [foot]. Yellow with a dark rim can be told
/// from everybody's own colour, and from the red of help and of pistes.
void paintCrown(Canvas canvas, Offset foot, double height) {
  final crown = Path()
    ..moveTo(-0.38 * _wide, 0)
    ..lineTo(-0.5 * _wide, -0.78)
    ..lineTo(-0.22 * _wide, -0.45)
    ..lineTo(0, -1)
    ..lineTo(0.22 * _wide, -0.45)
    ..lineTo(0.5 * _wide, -0.78)
    ..lineTo(0.38 * _wide, 0)
    ..close();
  canvas
    ..save()
    ..translate(foot.dx, foot.dy)
    ..scale(height)
    ..drawPath(
      crown,
      Paint()
        ..color = SkiColors.onGo
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.34
        ..strokeJoin = StrokeJoin.round,
    )
    ..drawPath(crown, Paint()..color = SkiColors.go)
    ..restore();
}

/// A crown on top of a round picture.
class CrownPainter extends CustomPainter {
  const CrownPainter();

  @override
  void paint(Canvas canvas, Size size) =>
      paintCrown(canvas, Offset(size.width / 2, size.height * 0.09), size.height * 0.1 + 6);

  @override
  bool shouldRepaint(CrownPainter old) => false;
}
