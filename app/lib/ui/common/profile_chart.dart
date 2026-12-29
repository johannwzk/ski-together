import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../services.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';

/// Height over distance of a lift or piste. Pistes are filled by steepness, so
/// one look shows where the steep part is.
class ProfileChart extends StatelessWidget {
  const ProfileChart({super.key, required this.heights, required this.lengthM, this.stepsDeg});

  /// Heights at equal distances.
  final List<double> heights;
  final double lengthM;

  /// Steepness of each step; null draws a plain profile.
  final List<double>? stepsDeg;

  factory ProfileChart.ofLine(List<GeoPoint> line) {
    final length = lineLengthM(line);
    final steps = (length / 10).ceil().clamp(1, 60);
    final heights = <double>[];
    var along = 0.0, i = 0;
    for (var s = 0; s <= steps; s++) {
      final d = length * s / steps;
      while (i + 2 < line.length && along + distanceM(line[i], line[i + 1]) < d) {
        along += distanceM(line[i], line[i + 1]);
        i++;
      }
      final len = math.max(0.1, distanceM(line[i], line[i + 1]));
      final t = ((d - along) / len).clamp(0.0, 1.0);
      heights.add(line[i].ele! + (line[i + 1].ele! - line[i].ele!) * t);
    }
    return ProfileChart(heights: heights, lengthM: length);
  }

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final label = Theme.of(context).textTheme.labelMedium!;
    final high = heights.reduce(math.max), low = heights.reduce(math.min);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 128,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('${fmt.ele(high)}', style: label),
                  Text('${fmt.ele(low)}', style: label),
                ],
              ),
              const SizedBox(width: 10),
              Expanded(
                child: CustomPaint(
                  painter: _ProfilePainter(
                    heights: heights,
                    colors: stepsDeg == null
                        ? null
                        : [
                            for (final deg in stepsDeg!)
                              steepnessSteps.colors(dark: context.isDark)[steepnessSteps.stepOf(
                                deg,
                              )],
                          ],
                    line: context.colors.ink,
                    fill: context.colors.sunken,
                    grid: context.colors.line,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerRight,
          child: Text('${fmt.distance(lengthM)}', style: label),
        ),
      ],
    );
  }
}

class _ProfilePainter extends CustomPainter {
  _ProfilePainter({
    required this.heights,
    required this.colors,
    required this.line,
    required this.fill,
    required this.grid,
  });

  final List<double> heights;
  final List<Color>? colors;
  final Color line;
  final Color fill;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    if (heights.length < 2) return;
    final high = heights.reduce(math.max), low = heights.reduce(math.min);
    const top = 8.0;
    final floor = size.height - 1;
    // Keep a base below the lowest point, so that flat ends stay visible.
    final span = math.max(20, high - low) * 1.12;
    double x(int i) => i / (heights.length - 1) * size.width;
    double y(int i) => floor - (heights[i] - low + span * 0.1) / span * (floor - top);

    for (final v in [top, floor]) {
      canvas.drawLine(Offset(0, v), Offset(size.width, v), Paint()..color = grid);
    }
    for (var i = 0; i + 1 < heights.length; i++) {
      final color = colors == null ? fill : colors![math.min(i, colors!.length - 1)];
      canvas.drawPath(
        Path()
          ..moveTo(x(i), floor)
          ..lineTo(x(i), y(i))
          // Overlap a little: no hairlines between the steps.
          ..lineTo(x(i + 1) + 0.5, y(i + 1))
          ..lineTo(x(i + 1) + 0.5, floor)
          ..close(),
        Paint()..color = color,
      );
    }
    final outline = Path()..moveTo(x(0), y(0));
    for (var i = 1; i < heights.length; i++) {
      outline.lineTo(x(i), y(i));
    }
    canvas.drawPath(
      outline,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ProfilePainter old) => old.heights != heights || old.line != line;
}
