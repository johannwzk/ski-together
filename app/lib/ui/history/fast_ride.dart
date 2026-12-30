import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'day_track.dart';
import 'fast_stretch.dart';

/// The top speed and the fastest 100 m, 500 m and 1 km of the day, each within a
/// single run. A tap shows on the map where it was, another one the day again.
class FastRide extends StatefulWidget {
  const FastRide({super.key, required this.day, required this.chosen});

  final DayTrack day;
  final ValueNotifier<FastStretch?> chosen;

  @override
  State<FastRide> createState() => _FastRideState();
}

class _FastRideState extends State<FastRide> {
  late final _all = fastStretches(widget.day);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.chosen,
    builder: (context, chosen, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in _all)
          _row(context, s, isChosen: chosen != null && s.lengthM == chosen.lengthM),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
          child: Text(S.fastRideText, style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    ),
  );

  Widget _row(BuildContext context, FastStretch s, {required bool isChosen}) {
    final fmt = context.fmt, c = context.colors, text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      selected: isChosen,
      child: InkWell(
        onTap: () => widget.chosen.value = isChosen ? null : s,
        child: Ink(
          color: isChosen ? c.sunken : null,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.title, style: text.titleSmall),
                    Text(s.when(fmt, widget.day), style: text.bodySmall),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text('${fmt.speed(s.speed)}', style: text.titleMedium),
              const SizedBox(width: 12),
              Icon(isChosen ? Icons.close_rounded : Icons.map_outlined, color: c.soft),
            ],
          ),
        ),
      ),
    );
  }
}
