import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../format.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'timeline_bar.dart';

/// "Versingbahn", "Pistes 24, 32, 30", "Off piste", "Break" or "Break / wait".
/// [here] is where the person is, if the day is not over.
String segmentTitle(List<Segment> segments, int index, SkiMap map, {GeoPoint? here}) {
  final s = segments[index];
  if (s.kind == SegmentKind.rest) {
    return isWait(segments, index, here: here, map: map) ? S.segmentWait : S.segmentRest;
  }
  if (s.kind == SegmentKind.lift) {
    return map.featureTitle(s.featureId) ?? s.featureName ?? S.segmentLift;
  }
  final refs = <String>{for (final id in s.featureIds) ...?map.pisteById[id]?.refs};
  return refs.length > 1 ? S.pisteNumbers([...refs]) : partTitle(s, map);
}

/// One piste of a run: "Piste 24" or "Off piste".
String partTitle(Segment part, SkiMap map) =>
    map.featureTitle(part.featureId) ?? part.featureName ?? S.offPiste;

/// Newest first while the day runs; a tap shows the stretch on the map.
class SegmentList extends StatelessWidget {
  const SegmentList({
    super.key,
    required this.segments,
    required this.onTap,
    this.newestFirst = true,
    this.here,
  });

  final List<Segment> segments;
  final void Function(int index) onTap;

  final bool newestFirst;

  /// Where the person is, if the day is not over.
  final GeoPoint? here;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: context.services.mapData.view,
    builder: (context, view, _) => Column(
      children: [
        for (final (i, s) in newestFirst ? segments.indexed.toList().reversed : segments.indexed)
          SegmentTile(
            segment: s,
            title: segmentTitle(segments, i, view.map, here: here),
            onTap: () => onTap(i),
          ),
      ],
    ),
  );
}

class SegmentTile extends StatelessWidget {
  const SegmentTile({super.key, required this.segment, required this.title, required this.onTap});

  final Segment segment;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final text = Theme.of(context).textTheme;
    final s = segment;
    final details = switch (s.kind) {
      SegmentKind.run => ['${fmt.distance(s.distanceM)}', S.downBy('${fmt.ele(s.descentM)}')],
      SegmentKind.lift => [
        '${fmt.exact(s.duration)}',
        s.isRideDown ? S.downBy('${fmt.ele(s.descentM)}') : S.upBy('${fmt.ele(s.ascentM)}'),
      ],
      SegmentKind.rest => <String>[],
    };
    final value = switch (s.kind) {
      SegmentKind.run => fmt.speed(s.maxSpeed),
      _ => fmt.duration(s.duration),
    };
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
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
                    Text(title, style: text.titleSmall),
                    Text(facts([fmt.time(s.start), ...details]), style: text.bodySmall),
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
