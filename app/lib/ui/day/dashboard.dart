import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/measure_text.dart';
import '../common/section.dart';
import '../format.dart';
import '../recording/live_now.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'time_split.dart';

/// The tiles of the day: speed, distance, time, vertical, altitude, steepness.
/// While recording the live values lead; for a finished day the totals do.
class Dashboard extends StatelessWidget {
  const Dashboard({super.key, required this.live});

  final LiveSnapshot live;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final s = live.stats;
    final recording = live.status == RecorderStatus.recording;
    final last = recording ? live.current : null;
    return Column(
      children: [
        _TileRow([
          recording
              ? _Tile(
                  label: S.speed,
                  value: fmt.speed(last?.speed),
                  notes: [
                    (S.maxSpeed, fmt.speed(s.maxSpeed)),
                    (S.avgSpeed, fmt.speed(s.avgSkiSpeed)),
                  ],
                )
              : _Tile(
                  label: S.maxSpeed,
                  value: fmt.speed(s.maxSpeed),
                  notes: [(S.avgSpeed, fmt.speed(s.avgSkiSpeed))],
                ),
          _Tile(
            label: S.skiDistance,
            value: fmt.far(s.skiDistanceM),
            notes: [
              (S.liftDistance, fmt.far(s.liftDistanceM)),
              (S.totalDistance, fmt.far(s.totalDistanceM)),
            ],
          ),
        ]),
        _TileRow([
          _Tile(
            label: S.descentLabel,
            value: fmt.ele(s.descentM),
            notes: [
              (S.ascent, fmt.ele(s.ascentM)),
              (S.runs, fmt.count(s.runCount)),
              (S.lifts, fmt.count(s.liftCount)),
            ],
          ),
          recording
              ? _Tile(
                  label: S.steepness,
                  value: fmt.slope(live.currentSlope),
                  notes: [
                    (S.steepest, fmt.slope(s.maxSlopeDeg)),
                    (S.average, fmt.slope(s.avgSlopeDeg)),
                  ],
                )
              : _Tile(
                  label: S.steepest,
                  value: fmt.slope(s.maxSlopeDeg),
                  notes: [(S.average, fmt.slope(s.avgSlopeDeg))],
                ),
        ]),
        _TileRow([
          recording
              ? _Tile(
                  label: S.altitude,
                  value: fmt.ele(last?.ele),
                  notes: [(S.highest, fmt.ele(s.maxEle)), (S.lowest, fmt.ele(s.minEle))],
                )
              : _Tile(
                  label: S.highest,
                  value: fmt.ele(s.maxEle),
                  notes: [(S.lowest, fmt.ele(s.minEle))],
                ),
          _Tile(
            label: S.time,
            value: fmt.duration(s.totalTime),
            notes: [
              (S.skiing, fmt.duration(s.skiTime)),
              (S.lifts, fmt.duration(s.liftTime)),
              (S.rest, fmt.duration(s.restTime)),
            ],
          ),
        ]),
        if (!recording) Section(child: TimeSplit(stats: s)),
        const SizedBox(height: 10),
      ],
    );
  }
}

class _TileRow extends StatelessWidget {
  const _TileRow(this.tiles);

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: context.colors.surface,
      border: Border(bottom: BorderSide(color: context.colors.line)),
    ),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, t) in tiles.indexed) ...[
            if (i > 0) VerticalDivider(color: context.colors.line, width: 1),
            Expanded(child: t),
          ],
        ],
      ),
    ),
  );
}

/// One large number and the smaller ones that belong to it.
class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.value, required this.notes});

  final String label;
  final Measure value;
  final List<(String, Measure)> notes;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.titleSmall!.copyWith(color: context.colors.soft)),
          const SizedBox(height: 4),
          MeasureText(value, size: 54),
          const SizedBox(height: 8),
          for (final (name, v) in notes)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      style: text.labelMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text('$v', style: text.titleSmall),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
