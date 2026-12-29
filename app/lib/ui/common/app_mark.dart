import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';

/// The two tracks of the app icon, without its background. Drawn like assets/icon.svg.
class AppMark extends StatelessWidget {
  const AppMark({super.key, this.size = 32});

  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _Tracks(context.colors.ink));
}

class _Tracks extends CustomPainter {
  const _Tracks(this.ink);

  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / 50)
      ..translate(-29, -29);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8.4
      ..strokeCap = StrokeCap.round;
    for (final (x, color) in [(36.0, ink), (56.0, SkiColors.go)]) {
      final track = Path()
        ..moveTo(x, 34)
        ..cubicTo(x, 54, x + 16, 52, x + 16, 74);
      canvas.drawPath(track, line..color = color);
    }
  }

  @override
  bool shouldRepaint(_Tracks old) => old.ink != ink;
}
