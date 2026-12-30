import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../services.dart';
import '../../theme/colors.dart';

/// The altitude over the time of a day, with handles to set moments in it. Between two handles
/// lies one part, in its own of the [colors]; a part without a colour is faded.
class TrackScrubber extends StatefulWidget {
  const TrackScrubber({
    super.key,
    required this.points,
    required this.handles,
    required this.colors,
    required this.onMoved,
    required this.onDone,
    this.snaps = const [],
  }) : assert(colors.length == handles.length + 1);

  final List<TrackPoint> points;
  final List<DateTime> handles;
  final List<Color?> colors;

  /// A handle is being pulled to a moment.
  final void Function(int handle, DateTime to) onMoved;
  final VoidCallback onDone;

  /// Where a handle likes to stop: starts and ends of lifts and runs.
  final List<DateTime> snaps;

  /// Room beside the profile, so that pulling at an end does not mean "back" to the phone.
  static const inset = 36.0;

  @override
  State<TrackScrubber> createState() => _TrackScrubberState();
}

class _TrackScrubberState extends State<TrackScrubber> {
  late List<(double, double)> _profile = _profileOf(widget.points);
  int? _held;
  DateTime? _snapped;

  DateTime get _start => widget.points.first.time;
  int get _span => math.max(1, widget.points.last.time.difference(_start).inMilliseconds);
  double _part(DateTime t) => t.difference(_start).inMilliseconds / _span;

  @override
  void didUpdateWidget(TrackScrubber old) {
    super.didUpdateWidget(old);
    if (!identical(old.points, widget.points)) _profile = _profileOf(widget.points);
  }

  void _take(double x, double width) {
    var best = 0;
    for (var i = 1; i < widget.handles.length; i++) {
      double far(int i) => (_part(widget.handles[i]) * width - x).abs();
      if (far(i) < far(best)) best = i;
    }
    _held = best;
    _pull(x, width);
  }

  void _pull(double x, double width) {
    var to = _start.add(Duration(milliseconds: (_span * (x / width).clamp(0, 1)).round()));
    DateTime? near;
    for (final t in widget.snaps) {
      if ((_part(t) * width - x).abs() < 7 &&
          (near == null || t.difference(to).abs() < near.difference(to).abs())) {
        near = t;
      }
    }
    if (near != null && near != _snapped) HapticFeedback.selectionClick();
    _snapped = near;
    to = near ?? to;
    widget.onMoved(_held!, to);
  }

  void _letGo() {
    if (_held == null) return;
    _held = null;
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth - 2 * TrackScrubber.inset;
        double x(Offset at) => at.dx - TrackScrubber.inset;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTapDown: (d) => _take(x(d.localPosition), width),
          onTapUp: (_) => _letGo(),
          onHorizontalDragStart: (d) => _take(x(d.localPosition), width),
          onHorizontalDragUpdate: (d) => _pull(x(d.localPosition), width),
          onHorizontalDragEnd: (_) => _letGo(),
          onHorizontalDragCancel: _letGo,
          child: CustomPaint(
            size: Size(box.maxWidth, 132 + MediaQuery.textScalerOf(context).scale(16)),
            painter: _ScrubberPainter(
              profile: _profile,
              handles: [for (final t in widget.handles) _part(t).clamp(0, 1)],
              colors: widget.colors,
              ink: c.ink,
              faded: c.rest,
              knob: c.surface,
              label: Theme.of(context).textTheme.labelMedium!,
              scaler: MediaQuery.textScalerOf(context),
              hours: _hours(context.fmt.time),
            ),
          ),
        );
      },
    );
  }

  List<(double, String)> _hours(String Function(DateTime) text) {
    final first = _start.toLocal();
    final hours = _span / Duration.millisecondsPerHour;
    final every = hours > 14
        ? 4
        : hours > 6
        ? 2
        : 1;
    return [
      for (var h = 1; h <= hours + 1; h++)
        if (DateTime(first.year, first.month, first.day, first.hour + h) case final t
            when t.hour % every == 0 && _part(t) <= 1)
          (_part(t), text(t)),
    ];
  }
}

/// Altitudes from 0 to 1 over the time from 0 to 1, in a few hundred steps.
List<(double, double)> _profileOf(List<TrackPoint> points) {
  final start = points.first.time;
  final span = math.max(1, points.last.time.difference(start).inMilliseconds);
  final step = math.max(1, points.length ~/ 400);
  final some = [for (var i = 0; i < points.length; i += step) points[i], points.last];
  final heights = [for (final p in some) ?p.ele];
  if (heights.isEmpty) return const [(0, 0.5), (1, 0.5)];
  final low = heights.reduce(math.min);
  // A flat day stays flat.
  final range = math.max(100, heights.reduce(math.max) - low);
  return [
    for (final p in some)
      if (p.ele case final ele?)
        (p.time.difference(start).inMilliseconds / span, (ele - low) / range),
  ];
}

class _ScrubberPainter extends CustomPainter {
  _ScrubberPainter({
    required this.profile,
    required this.handles,
    required this.colors,
    required this.ink,
    required this.faded,
    required this.knob,
    required this.label,
    required this.scaler,
    required this.hours,
  });

  final List<(double, double)> profile;
  final List<double> handles;
  final List<Color?> colors;
  final Color ink, faded, knob;
  final TextStyle label;
  final TextScaler scaler;
  final List<(double, String)> hours;

  static const _top = 26.0, _bottom = 126.0;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width - 2 * TrackScrubber.inset;
    double x(double part) => TrackScrubber.inset + part * width;
    final shape = Path()..moveTo(x(profile.first.$1), _bottom);
    for (final (t, h) in profile) {
      shape.lineTo(x(t), _bottom - 8 - h * (_bottom - _top - 14));
    }
    shape
      ..lineTo(x(profile.last.$1), _bottom)
      ..close();

    final edges = [0.0, ...handles, 1.0];
    for (final (i, color) in colors.indexed) {
      canvas
        ..save()
        ..clipRect(Rect.fromLTRB(x(edges[i]), 0, x(edges[i + 1]), _bottom))
        ..drawPath(shape, Paint()..color = color ?? faded)
        ..restore();
    }
    final line = Paint()
      ..color = ink
      ..strokeWidth = 1.5;
    canvas.drawLine(Offset(x(0), _bottom), Offset(x(1), _bottom), line);
    _drawHours(canvas, size, x, line);

    for (final h in handles) {
      final at = Offset(x(h), 14);
      canvas
        ..drawLine(
          at,
          Offset(x(h), _bottom),
          Paint()
            ..color = ink
            ..strokeWidth = 3,
        )
        ..drawCircle(at, 14, Paint()..color = ink);
      for (final side in const [-1.0, 1.0]) {
        canvas.drawPath(
          Path()
            ..moveTo(at.dx + side * 3, at.dy - 5)
            ..lineTo(at.dx + side * 8, at.dy)
            ..lineTo(at.dx + side * 3, at.dy + 5)
            ..close(),
          Paint()..color = knob,
        );
      }
    }
  }

  void _drawHours(Canvas canvas, Size size, double Function(double) x, Paint line) {
    var free = 0.0;
    for (final (part, name) in hours) {
      canvas.drawLine(Offset(x(part), _bottom), Offset(x(part), _bottom + 5), line);
      final text = TextPainter(
        text: TextSpan(text: name, style: label),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      final left = (x(part) - text.width / 2).clamp(0.0, size.width - text.width);
      if (left >= free) {
        text.paint(canvas, Offset(left, _bottom + 7));
        free = left + text.width + 10;
      }
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(_ScrubberPainter old) => true;
}
