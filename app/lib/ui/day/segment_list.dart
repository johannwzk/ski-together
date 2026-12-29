import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../format.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'timeline_bar.dart';

/// "Versingbahn", "Pistes 24, 32, 30", "Off piste" or "Break".
String segmentTitle(Segment s, SkiMap map) {
  if (s.kind == SegmentKind.rest) return S.segmentRest;
  if (s.kind == SegmentKind.lift) {
    return map.featureTitle(s.featureId) ?? s.featureName ?? S.segmentLift;
  }
  final refs = <String>[for (final id in s.featureIds) ?map.pisteById[id]?.ref];
  if (refs.length > 1) return S.pisteNumbers(refs);
  return map.featureTitle(s.featureId) ?? s.featureName ?? S.offPiste;
}

/// Newest first while the day runs; a tap shows the stretch on the map.
class SegmentList extends StatelessWidget {
  const SegmentList({
    super.key,
    required this.segments,
    required this.onTap,
    this.newestFirst = true,
  });

  final List<Segment> segments;
  final void Function(int index) onTap;

  final bool newestFirst;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (i, s) in newestFirst ? segments.indexed.toList().reversed : segments.indexed)
        SegmentTile(segment: s, onTap: () => onTap(i)),
    ],
  );
}

class SegmentTile extends StatelessWidget {
  const SegmentTile({super.key, required this.segment, required this.onTap});

  final Segment segment;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final text = Theme.of(context).textTheme;
    final map = context.services.mapData.view.value.map;
    final s = segment;
    final details = switch (s.kind) {
      SegmentKind.run => [
        '${fmt.distance(s.distanceM)}',
        '${fmt.ele(s.descentM)} ${S.down}',
        if (s.maxSlopeDeg != null) S.max('${fmt.slope(s.maxSlopeDeg)}'),
      ],
      SegmentKind.lift => ['${fmt.exact(s.duration)}', '${fmt.ele(s.ascentM)} ${S.up}'],
      SegmentKind.rest => <String>[],
    };
    final value = switch (s.kind) {
      SegmentKind.run => fmt.speed(s.maxSpeed),
      _ => fmt.duration(s.duration),
    };
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Container(
                width: 6,
                constraints: const BoxConstraints(minHeight: 42),
                color: segmentColor(context, s.kind),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(segmentTitle(s, map), style: text.titleSmall),
                    Text([fmt.time(s.start), ...details].join('  ·  '), style: text.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (s.kind != SegmentKind.lift) Text('$value', style: text.titleMedium),
              Icon(Icons.chevron_right_rounded, color: context.colors.soft),
            ],
          ),
        ),
      ),
    );
  }
}
