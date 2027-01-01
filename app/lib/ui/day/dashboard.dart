import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/hideable.dart';
import '../common/measure_text.dart';
import '../common/one_line.dart';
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
    final tiles = [
      for (final (part, tile) in [
        (
          ShownPart.speed,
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
        ),
        (
          ShownPart.distance,
          _Tile(
            label: S.skiDistance,
            value: fmt.far(s.skiDistanceM),
            notes: [
              (S.liftDistance, fmt.far(s.liftDistanceM)),
              (S.totalDistance, fmt.far(s.totalDistanceM)),
            ],
          ),
        ),
        (
          ShownPart.descent,
          _Tile(
            label: S.descentLabel,
            value: fmt.ele(s.descentM),
            notes: [
              (S.ascent, fmt.ele(s.ascentM)),
              (S.runs, fmt.count(s.runCount)),
              (S.lifts, fmt.count(s.liftCount)),
            ],
          ),
        ),
        (
          ShownPart.steepness,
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
        ),
        (
          ShownPart.altitude,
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
        ),
        (
          ShownPart.time,
          _Tile(
            label: S.time,
            value: fmt.duration(s.totalTime),
            notes: [
              (S.skiing, fmt.duration(s.skiTime)),
              (S.lifts, fmt.duration(s.liftTime)),
              (S.rest, fmt.duration(s.restTime)),
            ],
          ),
        ),
      ])
        if (context.shows(part)) Hideable(part, child: tile),
    ];
    return Column(
      children: [
        for (var i = 0; i < tiles.length; i += 2) _TileRow([...tiles.skip(i).take(2)]),
        if (!recording && context.shows(ShownPart.time))
          Hideable(
            ShownPart.time,
            child: Section(child: TimeSplit(stats: s)),
          ),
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
      padding: const EdgeInsets.fromLTRB(16, 6, 12, 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: text.titleSmall!.copyWith(color: context.colors.soft)),
          MeasureText(value, size: 46),
          const SizedBox(height: 2),
          for (final (name, v) in notes)
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Row(
                children: [
                  Expanded(
                    child: OneLine(name, style: text.labelMedium, alignment: Alignment.centerLeft),
                  ),
                  const SizedBox(width: 6),
                  Text('$v', style: text.titleSmall!.copyWith(height: 1.15)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
