import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/measure_text.dart';
import '../common/section.dart';
import '../services.dart';
import '../strings.dart';
import 'day_track.dart';
import 'notes/day_notes.dart';
import 'track_view.dart';

/// A day in the simple mode: where it went, the top speed, the distance, and
/// what the person added.
class SimpleDay extends StatelessWidget {
  const SimpleDay({super.key, required this.day, required this.track, required this.cursor});

  final SessionSummary day;
  final DayTrack track;
  final ValueNotifier<double> cursor;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final speed = context.shows(ShownPart.speed), distance = context.shows(ShownPart.distance);
    final details = ListView(
      children: [
        if (speed || distance)
          Section(
            child: StatRow([
              if (speed) Stat(S.maxSpeed, fmt.speed(day.stats.maxSpeed), size: 52),
              if (distance) Stat(S.skiDistance, fmt.far(day.stats.skiDistanceM), size: 52),
            ]),
          ),
        DayNotes(day: day),
      ],
    );
    return track.profile.length > 1
        ? TrackView(day: track, cursor: cursor, child: details)
        : details;
  }
}
