import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'day_track.dart';
import 'fast_stretch.dart';

/// Says above the map which stretch of the day it shows, and leads back to the day.
class StretchCard extends StatelessWidget {
  const StretchCard({super.key, required this.day, required this.stretch, required this.onClose});

  final DayTrack day;
  final FastStretch stretch;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt, text = Theme.of(context).textTheme;
    return Material(
      color: context.colors.surface,
      borderRadius: BorderRadius.circular(12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 7, 2, 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${stretch.title}: ${fmt.speed(stretch.speed)}', style: text.titleSmall),
                  Text(stretch.when(fmt, day), style: text.bodySmall),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: S.wholeDay,
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }
}
