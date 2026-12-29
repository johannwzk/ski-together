import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/measure_text.dart';
import '../services.dart';
import '../strings.dart';

/// The fastest 100 m, 500 m and 1 km of the day, each within a single run.
class FastRide extends StatefulWidget {
  const FastRide({super.key, required this.day});

  final SessionDetail day;

  static const lengths = [100.0, 500.0, 1000.0];

  @override
  State<FastRide> createState() => _FastRideState();
}

class _FastRideState extends State<FastRide> {
  late final List<double?> _speeds = [for (final l in FastRide.lengths) _best(l)];

  double? _best(double length) {
    double? best;
    for (final s in widget.day.segments) {
      if (s.kind != SegmentKind.run || s.distanceM < length) continue;
      final run = widget.day.points.sublist(s.startIndex, s.endIndex + 1);
      final speed = fastestStretch(run, length)?.speed;
      if (speed != null && speed > (best ?? 0)) best = speed;
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatRow([
          for (final (i, l) in FastRide.lengths.indexed)
            Stat(S.over(l == 1000 ? '1 km' : '${l.round()} m'), fmt.speed(_speeds[i])),
        ]),
        const SizedBox(height: 10),
        Text(S.fastRideText, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
