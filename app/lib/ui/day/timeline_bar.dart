import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';

Color segmentColor(BuildContext context, SegmentKind kind) => switch (kind) {
  SegmentKind.run => context.colors.run,
  SegmentKind.lift => context.colors.lift,
  SegmentKind.rest => context.colors.rest,
};

/// The whole day from left to right: runs, lifts and breaks as wide as they
/// took, with the clock below. Runs are full height, so the rhythm of the day
/// shows even without colours.
class TimelineBar extends StatelessWidget {
  const TimelineBar({
    super.key,
    required this.segments,
    this.selected,
    this.onTap,
    this.legend = true,
  });

  final List<Segment> segments;
  final int? selected;
  final void Function(int index)? onTap;
  final bool legend;

  /// Seconds the whole width stands for. The first minutes of a day must not
  /// fill all of it.
  static int _span(List<Segment> segments) =>
      math.max(segments.last.end.difference(segments.first.start).inSeconds, 45 * 60);

  /// The bar meant by a tap at [x]. Next to a wide bar a finger also reaches
  /// one that is only a few pixels wide.
  static int barAt(List<Segment> segments, double x, double width) {
    const finger = 14.0;
    final scale = width / _span(segments);
    double away(Segment s) {
      final from = s.start.difference(segments.first.start).inSeconds * scale;
      final half = s.duration.inSeconds * scale / 2;
      return (x - from - half).abs() / math.max(half, finger);
    }

    var best = 0;
    for (var i = 1; i < segments.length; i++) {
      if (away(segments[i]) < away(segments[best])) best = i;
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = Theme.of(context).textTheme.labelMedium!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label: S.dayTimeline,
          child: LayoutBuilder(
            builder: (context, box) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: onTap == null
                  ? null
                  : (d) => onTap!(barAt(segments, d.localPosition.dx, box.maxWidth)),
              child: SizedBox(
                height: 60 + MediaQuery.textScalerOf(context).scale(16),
                child: CustomPaint(
                  painter: _TimelinePainter(
                    segments: segments,
                    selected: selected,
                    colors: {for (final k in SegmentKind.values) k: segmentColor(context, k)},
                    ink: c.ink,
                    line: c.line,
                    label: style,
                    scaler: MediaQuery.textScalerOf(context),
                    time: context.fmt.time,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (legend) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 18,
            runSpacing: 4,
            children: [
              for (final (kind, name) in [
                (SegmentKind.run, S.runs),
                (SegmentKind.lift, S.lifts),
                (SegmentKind.rest, S.breaks),
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(width: 12, height: 12, color: segmentColor(context, kind)),
                    const SizedBox(width: 7),
                    Text(name, style: style),
                  ],
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _TimelinePainter extends CustomPainter {
  _TimelinePainter({
    required this.segments,
    required this.selected,
    required this.colors,
    required this.ink,
    required this.line,
    required this.label,
    required this.scaler,
    required this.time,
  });

  final List<Segment> segments;
  final int? selected;
  final Map<SegmentKind, Color> colors;
  final Color ink;
  final Color line;
  final TextStyle label;
  final TextScaler scaler;
  final String Function(DateTime) time;

  static const _bar = 48.0;

  @override
  void paint(Canvas canvas, Size size) {
    final start = segments.first.start;
    final span = TimelineBar._span(segments);
    double x(DateTime t) => t.difference(start).inSeconds / span * size.width;

    for (final (i, s) in segments.indexed) {
      final height = switch (s.kind) {
        SegmentKind.run => _bar,
        SegmentKind.lift => _bar * 0.55,
        SegmentKind.rest => _bar * 0.22,
      };
      final left = x(s.start);
      final rect = Rect.fromLTWH(left, _bar - height, math.max(1.5, x(s.end) - left - 1.5), height);
      final color = colors[s.kind]!;
      canvas.drawRect(
        rect,
        Paint()..color = selected == null || selected == i ? color : color.withValues(alpha: 0.35),
      );
    }
    canvas.drawLine(
      const Offset(0, _bar + 1),
      Offset(size.width, _bar + 1),
      Paint()
        ..color = line
        ..strokeWidth = 1.5,
    );
    _hours(canvas, size, start, start.add(Duration(seconds: span)), x);
  }

  void _hours(Canvas canvas, Size size, DateTime start, DateTime end, double Function(DateTime) x) {
    final first = start.toLocal();
    var free = 0.0;
    final hours = end.difference(start).inMinutes / 60;
    final every = hours > 7 ? 2 : 1;
    for (var h = 1; h <= hours + 1; h++) {
      final t = DateTime(first.year, first.month, first.day, first.hour + h);
      if (t.isAfter(end) || t.hour % every != 0) continue;
      canvas.drawLine(
        Offset(x(t), _bar + 1),
        Offset(x(t), _bar + 6),
        Paint()
          ..color = ink
          ..strokeWidth = 1.5,
      );
      final text = TextPainter(
        text: TextSpan(text: time(t), style: label),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      final left = (x(t) - text.width / 2).clamp(0.0, size.width - text.width);
      if (left < free) continue;
      text.paint(canvas, Offset(left, _bar + 8));
      free = left + text.width + 10;
    }
  }

  @override
  bool shouldRepaint(_TimelinePainter old) =>
      old.segments != segments || old.selected != selected || old.ink != ink;
}
