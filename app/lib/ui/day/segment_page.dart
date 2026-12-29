import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/measure_text.dart';
import '../common/profile_chart.dart';
import '../history/track_lines.dart';
import '../map/map_scene.dart';
import '../map/ski_map_view.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';
import 'segment_list.dart';
import 'timeline_bar.dart';

Future<void> openSegment(
  BuildContext context, {
  required List<Segment> segments,
  required List<TrackPoint> points,
  required int index,
}) => Navigator.push(
  context,
  MaterialPageRoute<void>(
    builder: (_) => SegmentPage(segments: segments, points: points, initial: index),
  ),
);

/// One run, lift or break on the map with its numbers. Arrows walk through the
/// day in order.
class SegmentPage extends StatefulWidget {
  const SegmentPage({
    super.key,
    required this.segments,
    required this.points,
    required this.initial,
  });

  final List<Segment> segments;
  final List<TrackPoint> points;
  final int initial;

  @override
  State<SegmentPage> createState() => _SegmentPageState();
}

class _SegmentPageState extends State<SegmentPage> {
  final _map = SkiMapController();
  late int _index = widget.initial;

  static const _padding = EdgeInsets.all(56);

  Segment get _segment => widget.segments[_index];

  List<TrackPoint> get _points => widget.points.sublist(
    _segment.startIndex.clamp(0, widget.points.length - 1),
    (_segment.endIndex + 1).clamp(1, widget.points.length),
  );

  void _go(int step) {
    setState(() => _index += step);
    _map.fit([for (final p in _points) p.geo], padding: _padding);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final map = context.services.mapData.view.value.map;
    final points = _points;
    final line = [for (final p in points) p.geo];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: c.surface,
        title: Text(segmentTitle(_segment, map)),
        actions: [
          IconButton(
            tooltip: S.earlier,
            onPressed: _index == 0 ? null : () => _go(-1),
            icon: const Icon(Icons.chevron_left_rounded, size: 34),
          ),
          IconButton(
            tooltip: S.laterOn,
            onPressed: _index == widget.segments.length - 1 ? null : () => _go(1),
            icon: const Icon(Icons.chevron_right_rounded, size: 34),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: SkiMapView(
              controller: _map,
              initialFit: line,
              padding: _padding,
              faded: true,
              scene: MapScene(
                skiMap: map,
                track: _segment.kind == SegmentKind.run
                    ? coloredTrack(points, speedSteps, dark: context.isDark)
                    : [TrackLine(line, segmentColor(context, _segment.kind), casing: c.ink)],
                me: _segment.kind == SegmentKind.rest ? line.first : null,
                meColor: context.settings.color,
              ),
            ),
          ),
          Container(
            color: c.surface,
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
            child: SafeArea(top: false, child: _numbers(context, points)),
          ),
        ],
      ),
    );
  }

  Widget _numbers(BuildContext context, List<TrackPoint> points) {
    final fmt = context.fmt;
    final s = _segment;
    final heights = [for (final p in chartSeries(points, maxPoints: 80)) ?p.ele];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 18,
      children: [
        TimelineBar(segments: widget.segments, selected: _index),
        if (s.kind == SegmentKind.run) ...[
          StatRow([
            Stat(S.maxSpeed, fmt.speed(s.maxSpeed)),
            Stat(S.average, fmt.speed(s.avgSpeed)),
            Stat(S.time, fmt.exact(s.duration)),
          ]),
          StatRow([
            Stat(S.length, fmt.distance(s.distanceM)),
            Stat(S.vertical, fmt.ele(s.descentM)),
            Stat(S.steepest, fmt.slope(s.maxSlopeDeg)),
          ]),
        ] else if (s.kind == SegmentKind.lift)
          StatRow([
            Stat(S.time, fmt.exact(s.duration)),
            Stat(S.vertical, fmt.ele(s.ascentM)),
            Stat(S.length, fmt.distance(s.distanceM)),
          ])
        else
          StatRow([Stat(S.time, fmt.duration(s.duration)), Stat(S.altitude, fmt.ele(s.startEle))]),
        if (s.kind == SegmentKind.run && heights.length > 2)
          ProfileChart(heights: heights, lengthM: s.distanceM),
      ],
    );
  }
}
