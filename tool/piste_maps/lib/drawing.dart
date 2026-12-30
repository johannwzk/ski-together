import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';

/// A line drawn on the picture, in widths of the picture.
class PlanLine {
  PlanLine(this.index, this.style, this.points) {
    along.add(0);
    for (var i = 0; i + 1 < points.length; i++) {
      along.add(along.last + points[i].distanceTo(points[i + 1]));
    }
  }

  final int index;

  /// Colour and width as `#rrggbb/1.33`, with `/dash` behind it for dashed lines.
  final String style;
  final List<PicturePoint> points;
  final along = <double>[];

  double get length => along.last;

  PicturePoint at(double distance) {
    for (var i = 1; i < points.length; i++) {
      if (along[i] < distance) continue;
      final part = along[i] - along[i - 1];
      final s = part == 0 ? 0.0 : (distance - along[i - 1]) / part;
      final a = points[i - 1], b = points[i];
      return PicturePoint(a.x + (b.x - a.x) * s, a.y + (b.y - a.y) * s);
    }
    return points.last;
  }

  double distanceTo(PicturePoint p) {
    var best = double.infinity;
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1], dx = points[i].x - a.x, dy = points[i].y - a.y;
      final len2 = dx * dx + dy * dy;
      final s = len2 == 0 ? 0.0 : (((p.x - a.x) * dx + (p.y - a.y) * dy) / len2).clamp(0.0, 1.0);
      best = math.min(best, PicturePoint(a.x + dx * s, a.y + dy * s).distanceTo(p));
    }
    return best;
  }
}

/// A word on the picture and its middle.
typedef Label = ({String text, PicturePoint at});

/// The drawn lines of a PDF page that `pdftocairo -svg` has turned into an SVG, with the
/// frame of the picture in points of the page.
List<PlanLine> readLines(String svg, PictureFrame frame) {
  final path = RegExp(r'<path\b[^>]*\bstroke="rgb[^>]*>');
  final attribute = RegExp(r'([a-z\-]+)="([^"]*)"');
  final number = RegExp(r'-?[\d.]+(?:e-?\d+)?');
  final token = RegExp(r'[MLCZz]|-?[\d.]+(?:e-?\d+)?');
  final lines = <PlanLine>[];
  for (final match in path.allMatches(svg)) {
    final a = {for (final m in attribute.allMatches(match[0]!)) m[1]!: m[2]!};
    final d = a['d'];
    if (d == null) continue;
    final t = a['transform'] == null
        ? const [1.0, 0.0, 0.0, 1.0, 0.0, 0.0]
        : [for (final m in number.allMatches(a['transform']!)) double.parse(m[0]!)];
    final scale = math.sqrt((t[0] * t[3] - t[1] * t[2]).abs());
    final colour = [
      for (final m in number.allMatches(a['stroke']!).take(3))
        (double.parse(m[0]!) * 2.55).round().toRadixString(16).padLeft(2, '0'),
    ].join();
    final width = (double.tryParse(a['stroke-width'] ?? '1') ?? 1) * scale;
    final style =
        '#$colour/${width.toStringAsFixed(2)}${(a['stroke-dasharray'] ?? '').isEmpty ? '' : '/dash'}';

    void finish(List<(double, double)> raw) {
      final points = <PicturePoint>[];
      for (final (x, y) in raw) {
        final p = frame.point(t[0] * x + t[2] * y + t[4], t[1] * x + t[3] * y + t[5]);
        if (points.isEmpty || points.last.distanceTo(p) > 1e-4) points.add(p);
      }
      if (points.length < 2) return;
      // Only the stretches inside the picture.
      for (var i = 0; i < points.length;) {
        if (!frame.shows(points[i])) {
          i++;
          continue;
        }
        var end = i;
        while (end + 1 < points.length && frame.shows(points[end + 1])) {
          end++;
        }
        if (end > i) {
          final line = PlanLine(lines.length, style, points.sublist(i, end + 1));
          if (line.length > 0.004) lines.add(line);
        }
        i = end + 1;
      }
    }

    final tokens = [for (final m in token.allMatches(d)) m[0]!];
    double n(int i) => double.parse(tokens[i]);
    var raw = <(double, double)>[];
    for (var i = 0; i < tokens.length;) {
      switch (tokens[i]) {
        case 'M':
          finish(raw);
          raw = [(n(i + 1), n(i + 2))];
          i += 3;
        case 'L':
          raw.add((n(i + 1), n(i + 2)));
          i += 3;
        case 'C':
          final (x0, y0) = raw.last;
          for (var s = 1; s <= 6; s++) {
            final v = s / 6, u = 1 - v;
            final b0 = u * u * u, b1 = 3 * u * u * v, b2 = 3 * u * v * v, b3 = v * v * v;
            raw.add((
              b0 * x0 + b1 * n(i + 1) + b2 * n(i + 3) + b3 * n(i + 5),
              b0 * y0 + b1 * n(i + 2) + b2 * n(i + 4) + b3 * n(i + 6),
            ));
          }
          i += 7;
        case 'Z' || 'z':
          if (raw.isNotEmpty) raw.add(raw.first);
          i++;
        default:
          i++;
      }
    }
    finish(raw);
  }
  return lines;
}

/// The words of `pdftotext -bbox`.
List<Label> readLabels(String html, PictureFrame frame) => [
  for (final m in RegExp(
    r'xMin="([\d.-]+)" yMin="([\d.-]+)" xMax="([\d.-]+)" yMax="([\d.-]+)">([^<]*)<',
  ).allMatches(html))
    (
      text: m[5]!.replaceAll('&amp;', '&').trim(),
      at: frame.point(
        (double.parse(m[1]!) + double.parse(m[3]!)) / 2,
        (double.parse(m[2]!) + double.parse(m[4]!)) / 2,
      ),
    ),
];

/// The part of a page that is the panorama, in points of the page: many plans are leaflets
/// with advertisements around the picture.
class PictureFrame {
  const PictureFrame(this.left, this.top, this.right, this.bottom, {this.without = const []});

  final double left;
  final double top;
  final double right;
  final double bottom;

  /// Boxes inside the picture that show something else, such as a magnified detail or the
  /// legend; left, top, right, bottom in widths of the picture.
  final List<List<double>> without;

  double get ratio => (bottom - top) / (right - left);

  PicturePoint point(double x, double y) =>
      PicturePoint((x - left) / (right - left), (y - top) / (right - left));

  bool shows(PicturePoint p) =>
      p.x >= 0 &&
      p.x <= 1 &&
      p.y >= 0 &&
      p.y <= ratio &&
      !without.any((b) => p.x > b[0] && p.x < b[2] && p.y > b[1] && p.y < b[3]);
}
