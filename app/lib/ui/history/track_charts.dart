import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../format.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'day_track.dart';
import 'scrub_area.dart';

/// Altitude and speed over distance or time, one above the other. A finger on
/// either moves the same [cursor] as the slider under the map.
class TrackCharts extends StatefulWidget {
  const TrackCharts({super.key, required this.day, required this.cursor, this.shown});

  final DayTrack day;
  final ValueNotifier<double> cursor;

  /// The run or lift to show; null for the whole day.
  final int? shown;

  @override
  State<TrackCharts> createState() => _TrackChartsState();
}

class _TrackChartsState extends State<TrackCharts> {
  late final _from = widget.shown == null ? 0.0 : widget.day.startOf(widget.shown!);
  late final _to = widget.shown == null ? widget.day.end : widget.day.endOf(widget.shown!);
  late final _series = widget.day.profile.series(from: _from, to: _to, maxPoints: 400);
  bool _byTime = false;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final profile = widget.day.profile;
    final startM = profile.at(_from).distanceM;
    final lengthM = math.max(profile.at(_to).distanceM - startM, 1.0);
    final seconds = math.max(_to - _from, 1.0);

    // Time counts from the full hour before, so that the labels are round.
    final start = profile.at(_from).time.toLocal();
    final hour = DateTime(start.year, start.month, start.day, start.hour);
    final axis = _byTime
        ? _Axis(
            from: start.difference(hour).inSeconds.toDouble(),
            span: seconds,
            step: [
              60,
              120,
              300,
              600,
              900,
              1800,
              3600,
              7200,
            ].firstWhere((s) => s * 4 >= seconds, orElse: () => 14400).toDouble(),
            label: (v) => fmt.time(hour.add(Duration(seconds: v.round()))),
          )
        : _Axis.round(span: fmt.farValue(lengthM), unit: fmt.farUnit);
    final x = [
      for (final p in _series)
        axis.from + (_byTime ? p.elapsed.inMilliseconds / 1000 : fmt.farValue(p.distanceM)),
    ];

    Widget chart(
      String title,
      String unit,
      double? Function(ChartPoint) value,
      double? Function(TrackMoment) valueAt, {
      bool altitude = false,
    }) => _Chart(
      title: S.withUnit(title, unit),
      spots: [
        for (final (i, p) in _series.indexed)
          if (value(p) case final v?) FlSpot(x[i], v) else FlSpot.nullSpot,
      ],
      altitude: altitude,
      axis: axis,
      cursor: widget.cursor,
      cursorAt: () {
        final at = profile.at(widget.cursor.value.clamp(_from, _to));
        final part = _byTime
            ? (widget.cursor.value - _from) / seconds
            : (at.distanceM - startM) / lengthM;
        return (part.clamp(0.0, 1.0), valueAt(at));
      },
      onScrub: (part) => widget.cursor.value = _byTime
          ? _from + part * seconds
          : profile.secondsAtDistance(startM + part * lengthM).clamp(_from, _to),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: false, label: Text(S.chartByDistance)),
            ButtonSegment(value: true, label: Text(S.chartByTime)),
          ],
          selected: {_byTime},
          onSelectionChanged: (s) => setState(() => _byTime = s.first),
        ),
        const SizedBox(height: 16),
        chart(
          S.chartAltitude,
          fmt.eleUnit,
          (p) => p.ele == null ? null : fmt.eleValue(p.ele!),
          (m) => m.ele == null ? null : fmt.eleValue(m.ele!),
          altitude: true,
        ),
        const SizedBox(height: 18),
        chart(
          S.chartSpeed,
          fmt.speedUnit,
          (p) => p.speed == null ? null : fmt.speedValue(p.speed!),
          (m) => fmt.speedValue(m.speed),
        ),
      ],
    );
  }
}

/// A distance between grid lines that gives round numbers and about [lines] of them.
double _roundStep(double span, int lines) {
  final raw = math.max(span, 1e-6) / lines;
  final size = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  return [1, 2, 5, 10].map((f) => f * size).firstWhere((s) => s >= raw);
}

String _plain(double v, double step) =>
    decimal(v, step >= 1 ? 0 : math.min(3, (-math.log(step) / math.ln10).ceil()));

/// The horizontal axis, the same for both charts.
class _Axis {
  const _Axis({this.from = 0, required this.span, required this.step, required this.label});

  factory _Axis.round({required double span, required String unit}) {
    final step = _roundStep(span, 4);
    return _Axis(span: span, step: step, label: (v) => '${_plain(v, step)} $unit');
  }

  final double from, span, step;
  final String Function(double) label;
}

class _Chart extends StatelessWidget {
  const _Chart({
    required this.title,
    required this.spots,
    required this.altitude,
    required this.axis,
    required this.cursor,
    required this.cursorAt,
    required this.onScrub,
  });

  final String title;
  final List<FlSpot> spots;

  /// Drawn as a mountain on its own scale; speed as a line from zero.
  final bool altitude;
  final _Axis axis;
  final Listenable cursor;

  /// Where the cursor is along the axis, 0 to 1, and the value there.
  final (double, double?) Function() cursorAt;
  final ValueChanged<double> onScrub;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final known = [
      for (final s in spots)
        if (s.isNotNull()) s.y,
    ];
    if (known.isEmpty) return const SizedBox.shrink();
    final low = altitude ? known.reduce(math.min) : 0.0, high = known.reduce(math.max);
    final step = _roundStep(math.max(high - low, 10), 3);
    final minY = (low / step).floorToDouble() * step;
    final maxY = math.max((high / step).ceilToDouble() * step, minY + step);
    final label = text.labelMedium!;
    final left = scaler.scale(46), bottom = scaler.scale(24);
    final line = altitude ? c.ink : c.run;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: text.labelLarge),
        const SizedBox(height: 10),
        ScrubArea(
          left: left,
          onScrub: onScrub,
          child: SizedBox(
            height: 140 + bottom,
            child: Stack(
              children: [
                // Drawn once; only the cursor above it follows the finger.
                RepaintBoundary(
                  child: LineChart(
                    duration: Duration.zero,
                    LineChartData(
                      minX: axis.from,
                      maxX: axis.from + axis.span,
                      minY: minY,
                      maxY: maxY,
                      clipData: const FlClipData.all(),
                      borderData: FlBorderData(
                        border: Border(bottom: BorderSide(color: c.soft)),
                      ),
                      gridData: FlGridData(
                        drawVerticalLine: false,
                        horizontalInterval: step,
                        getDrawingHorizontalLine: (_) => FlLine(color: c.line, strokeWidth: 1),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: step,
                            reservedSize: left,
                            getTitlesWidget: (v, meta) => SideTitleWidget(
                              meta: meta,
                              child: Text(_plain(v, step), style: label),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: axis.step,
                            minIncluded: false,
                            maxIncluded: false,
                            reservedSize: bottom,
                            getTitlesWidget: (v, meta) => SideTitleWidget(
                              meta: meta,
                              space: 6,
                              fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                              child: Text(axis.label(v), style: label),
                            ),
                          ),
                        ),
                      ),
                      lineTouchData: const LineTouchData(enabled: false),
                      lineBarsData: [
                        LineChartBarData(
                          spots: spots,
                          color: line,
                          barWidth: 2,
                          isStrokeJoinRound: true,
                          dotData: const FlDotData(show: false),
                          belowBarData: BarAreaData(show: altitude, color: c.sunken),
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: left,
                  right: 0,
                  top: 0,
                  bottom: bottom,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _CursorPainter(
                        cursor: cursor,
                        at: () {
                          final (x, value) = cursorAt();
                          return (x, value == null ? null : (value - minY) / (maxY - minY));
                        },
                        ink: c.ink,
                        ring: c.surface,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CursorPainter extends CustomPainter {
  _CursorPainter({
    required Listenable cursor,
    required this.at,
    required this.ink,
    required this.ring,
  }) : super(repaint: cursor);

  /// 0 to 1 from the left and from the bottom.
  final (double, double?) Function() at;
  final Color ink;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final (part, value) = at();
    final x = part * size.width;
    canvas.drawLine(
      Offset(x, 0),
      Offset(x, size.height),
      Paint()
        ..color = ink
        ..strokeWidth = 1.5,
    );
    if (value == null) return;
    final dot = Offset(x, size.height * (1 - value.clamp(0.0, 1.0)));
    canvas
      ..drawCircle(dot, 7, Paint()..color = ring)
      ..drawCircle(dot, 5, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(_CursorPainter old) => true;
}
