import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:ski_core/ski_core.dart';

/// Where the map looks: straight down, north up.
class MapCamera {
  const MapCamera(this.center, this.zoom);

  final GeoPoint center;
  final double zoom;

  /// Size of the whole world in logical pixels.
  double get _world => 512 * math.pow(2, zoom).toDouble();

  static Offset _mercator(GeoPoint p) {
    final s = math.sin(p.lat * math.pi / 180);
    return Offset(p.lon / 360 + 0.5, 0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi));
  }

  static GeoPoint _unmercator(Offset o) =>
      GeoPoint(math.atan(_sinh((0.5 - o.dy) * 2 * math.pi)) * 180 / math.pi, (o.dx - 0.5) * 360);

  static double _sinh(double x) => (math.exp(x) - math.exp(-x)) / 2;

  double get metersPerPixel =>
      2 * math.pi * earthRadiusM * math.cos(center.lat * math.pi / 180) / _world;

  /// Position of [p] on a map of [size].
  Offset project(GeoPoint p, Size size) =>
      (_mercator(p) - _mercator(center)) * _world + size.center(Offset.zero);

  /// Whether [p] is on a map of [size] without [padding], not only just.
  bool shows(GeoPoint p, Size size, {EdgeInsets padding = EdgeInsets.zero}) =>
      padding.deflateRect(Offset.zero & size).deflate(20).contains(project(p, size));

  /// Null for a place that is not on a map of [size].
  double? pixelsPerMetre(GeoPoint p, Size size) =>
      (Offset.zero & size).inflate(30).contains(project(p, size)) ? 1 / metersPerPixel : null;

  GeoPoint unproject(Offset o, Size size) =>
      _unmercator(_mercator(center) + (o - size.center(Offset.zero)) / _world);

  /// Close enough for a run, with some of what is around it.
  static const fitZoom = 14.8;

  /// The camera that shows all [points] inside [size] without [padding].
  static MapCamera fit(
    List<GeoPoint> points,
    Size size, {
    EdgeInsets padding = EdgeInsets.zero,
    double maxZoom = fitZoom,
  }) {
    if (points.isEmpty) return const MapCamera(GeoPoint(46.8, 10.5), 6);
    var box = Rect.fromPoints(_mercator(points.first), _mercator(points.first));
    for (final p in points) {
      final o = _mercator(p);
      box = box.expandToInclude(Rect.fromPoints(o, o));
    }
    final inner = padding.deflateSize(size);
    final scale = math.min(
      math.max(40, inner.width) / math.max(box.width, 1e-9),
      math.max(40, inner.height) / math.max(box.height, 1e-9),
    );
    final zoom = math.min(maxZoom, math.log(scale / 512) / math.ln2);
    final world = 512 * math.pow(2, zoom).toDouble();
    // Move the centre so that the points sit in the middle of the free part.
    final shift = Offset(padding.right - padding.left, padding.bottom - padding.top) / 2 / world;
    return MapCamera(_unmercator(box.center + shift), zoom);
  }
}
