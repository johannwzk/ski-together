import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/measure_text.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';

/// Altitude and speed over distance or time, one above the other. A finger on
/// either marks the same moment in both and on the map.
class TrackCharts extends StatefulWidget {
  const TrackCharts({super.key, required this.points, required this.marked});

  final List<TrackPoint> points;
  final ValueNotifier<GeoPoint?> marked;

  @override
  State<TrackCharts> createState() => _TrackChartsState();
}

class _TrackChartsState extends State<TrackCharts> {
  late final List<ChartPoint> _series = chartSeries(widget.points, maxPoints: 400);
  bool _byTime = false;
  int? _index;

  double _x(ChartPoint p, Fmt fmt) =>
      _byTime ? p.elapsed.inSeconds / 3600 : fmt.farValue(p.distanceM);

  void _mark(int? index) {
    if (index == _index) return;
    setState(() => _index = index);
    if (index == null) {
      widget.marked.value = null;
      return;
    }
    final at = widget.points.first.time.add(_series[index].elapsed);
    var lo = 0, hi = widget.points.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      widget.points[mid].time.isBefore(at) ? lo = mid + 1 : hi = mid;
    }
    widget.marked.value = widget.points[lo].geo;
  }

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final text = Theme.of(context).textTheme;
    final at = _index == null ? null : _series[_index!];
    final start = widget.points.first.time;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text(S.chartByDistance)),
            ButtonSegment(value: true, label: Text(S.chartByTime)),
          ],
          selected: {_byTime},
          onSelectionChanged: (s) => setState(() => _byTime = s.first),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: MediaQuery.textScalerOf(context).scale(22),
          child: Text(
            at == null
                ? S.chartHint
                : S.chartAt(fmt.time(start.add(at.elapsed)), '${fmt.far(at.distanceM)}'),
            style: text.bodySmall,
          ),
        ),
        const SizedBox(height: 8),
        _Chart(
          title: S.chartAltitude,
          value: at == null ? null : fmt.ele(at.ele),
          unit: fmt.eleUnit,
          spots: [
            for (final p in _series)
              p.ele == null ? FlSpot.nullSpot : FlSpot(_x(p, fmt), fmt.eleValue(p.ele!)),
          ],
          color: context.colors.lift,
          filled: true,
          marked: _index,
          onMark: _mark,
        ),
        const SizedBox(height: 18),
        _Chart(
          title: S.chartSpeed,
          value: at == null ? null : fmt.speed(at.speed),
          unit: fmt.speedUnit,
          spots: [
            for (final p in _series)
              p.speed == null ? FlSpot.nullSpot : FlSpot(_x(p, fmt), fmt.speedValue(p.speed!)),
          ],
          color: context.colors.run,
          fromZero: true,
          marked: _index,
          onMark: _mark,
          bottom: _byTime
              ? (v) => fmt.time(start.add(Duration(seconds: (v * 3600).round())))
              : (v) => '${_plain(v)} ${fmt.farUnit}',
        ),
      ],
    );
  }
}

String _plain(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);

/// A distance between grid lines that gives round numbers and about [lines] of them.
double _roundStep(double span, int lines) {
  final raw = math.max(span, 1e-6) / lines;
  final size = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  return [1, 2, 5, 10].map((f) => f * size).firstWhere((s) => s >= raw);
}

class _Chart extends StatelessWidget {
  const _Chart({
    required this.title,
    required this.value,
    required this.unit,
    required this.spots,
    required this.color,
    required this.marked,
    required this.onMark,
    this.filled = false,
    this.fromZero = false,
    this.bottom,
  });

  final String title;

  /// At the finger.
  final Measure? value;
  final String unit;
  final List<FlSpot> spots;
  final Color color;
  final int? marked;
  final ValueChanged<int?> onMark;
  final bool filled;
  final bool fromZero;

  /// Labels of the shared horizontal axis; only the lower chart has them.
  final String Function(double)? bottom;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final known = spots.where((s) => s.isNotNull()).toList();
    if (known.isEmpty) return const SizedBox.shrink();
    final low = fromZero ? 0.0 : known.map((s) => s.y).reduce(math.min);
    final high = known.map((s) => s.y).reduce(math.max);
    final step = _roundStep(math.max(high - low, 10), 3);
    final minY = (low / step).floorToDouble() * step;
    final maxY = (high / step).ceilToDouble() * step;
    final minX = known.first.x, maxX = known.last.x;
    final stepX = _roundStep(maxX - minX, 4);
    final label = text.labelMedium!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: Text('$title, $unit', style: text.labelLarge)),
            SizedBox(
              height: scaler.scale(30),
              child: value == null ? null : MeasureText(value!, size: 26),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 150 + (bottom == null ? 0 : scaler.scale(24)),
          child: LineChart(
            duration: Duration.zero,
            LineChartData(
              minX: minX,
              maxX: maxX,
              minY: minY,
              maxY: maxY,
              clipData: const FlClipData.all(),
              borderData: FlBorderData(
                show: true,
                border: Border(bottom: BorderSide(color: c.soft, width: 1)),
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
                    reservedSize: scaler.scale(46),
                    getTitlesWidget: (v, meta) => SideTitleWidget(
                      meta: meta,
                      child: Text(_plain(v), style: label),
                    ),
                  ),
                ),
                bottomTitles: bottom == null
                    ? const AxisTitles()
                    : AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          interval: stepX,
                          minIncluded: false,
                          maxIncluded: false,
                          reservedSize: scaler.scale(24),
                          getTitlesWidget: (v, meta) => SideTitleWidget(
                            meta: meta,
                            space: 6,
                            child: Text(bottom!(v), style: label),
                          ),
                        ),
                      ),
              ),
              extraLinesData: ExtraLinesData(
                verticalLines: [
                  if (marked != null && spots[marked!].isNotNull())
                    VerticalLine(x: spots[marked!].x, color: c.ink, strokeWidth: 1.5),
                ],
              ),
              lineTouchData: LineTouchData(
                handleBuiltInTouches: false,
                touchSpotThreshold: double.infinity,
                touchCallback: (event, touch) {
                  final spot = touch?.lineBarSpots?.firstOrNull;
                  if (spot != null) onMark(spot.spotIndex);
                },
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: spots,
                  color: filled ? c.ink : color,
                  barWidth: 2,
                  isStrokeJoinRound: true,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(show: filled, color: c.sunken),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
