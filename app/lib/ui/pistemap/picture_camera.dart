import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:ski_core/ski_core.dart';

/// Which part of a piste map is seen, and how large.
@immutable
class PictureCamera {
  const PictureCamera(this.center, this.widthPx);

  final PicturePoint center;

  /// Width of the whole picture on the screen, in logical pixels.
  final double widthPx;

  Offset project(PicturePoint p, Size size) =>
      Offset(p.x - center.x, p.y - center.y) * widthPx + size.center(Offset.zero);

  PicturePoint unproject(Offset o, Size size) {
    final from = (o - size.center(Offset.zero)) / widthPx;
    return PicturePoint(center.x + from.dx, center.y + from.dy);
  }

  bool shows(PicturePoint p, Size size, {EdgeInsets padding = EdgeInsets.zero}) =>
      padding.deflateRect(Offset.zero & size).deflate(20).contains(project(p, size));

  PictureCamera movedBy(Offset px) =>
      PictureCamera(PicturePoint(center.x - px.dx / widthPx, center.y - px.dy / widthPx), widthPx);

  /// Another size, with what is at [focus] staying there.
  PictureCamera resized(double toPx, Offset focus, Size size) {
    final fixed = unproject(focus, size);
    final from = (focus - size.center(Offset.zero)) / toPx;
    return PictureCamera(PicturePoint(fixed.x - from.dx, fixed.y - from.dy), toPx);
  }

  /// The camera that shows [box], in widths of the picture, inside [size] without [padding].
  static PictureCamera fit(
    Rect box,
    Size size, {
    EdgeInsets padding = EdgeInsets.zero,
    double maxWidthPx = double.infinity,
  }) {
    final inner = padding.deflateSize(size);
    final widthPx = math.min(
      maxWidthPx,
      math.min(
        math.max(40, inner.width) / math.max(box.width, 1e-6),
        math.max(40, inner.height) / math.max(box.height, 1e-6),
      ),
    );
    final shift = Offset(padding.right - padding.left, padding.bottom - padding.top) / 2 / widthPx;
    final at = box.center + shift;
    return PictureCamera(PicturePoint(at.dx, at.dy), widthPx);
  }

  static PictureCamera between(PictureCamera a, PictureCamera b, double t) {
    // Evenly in size, and in place by what is left to go, so that the way looks straight.
    final widthPx = a.widthPx * math.pow(b.widthPx / a.widthPx, t);
    final same = (b.widthPx / a.widthPx - 1).abs() < 0.001;
    final part = same ? t : (1 / a.widthPx - 1 / widthPx) / (1 / a.widthPx - 1 / b.widthPx);
    return PictureCamera(
      PicturePoint(
        a.center.x + (b.center.x - a.center.x) * part,
        a.center.y + (b.center.y - a.center.y) * part,
      ),
      widthPx,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PictureCamera && other.center == center && other.widthPx == widthPx;

  @override
  int get hashCode => Object.hash(center, widthPx);
}
