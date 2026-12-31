import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../services.dart';
import '../strings.dart';
import 'arrivals.dart';
import 'late_lifts.dart';
import 'meeting.dart';
import 'my_place.dart';

/// How long it takes to get to a place: for everybody in the group, or for me.
class TimesTo extends StatefulWidget {
  const TimesTo(this.at, {super.key, required this.me});

  final GeoPoint at;
  final GeoPoint? me;

  @override
  State<TimesTo> createState() => _TimesToState();
}

class _TimesToState extends State<TimesTo> with MyPlace {
  Future<PlaceTimes>? _times;

  @override
  GeoPoint? get me => widget.me;

  @override
  void askAgain() => setState(_ask);

  void _ask() {
    _times = mapComing
        ? null
        : Meeting.of(context.services, myPlace, foundAt: foundAt).arrivals(widget.at);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_times == null) _ask();
  }

  @override
  Widget build(BuildContext context) {
    final group = context.services.group.view.value;
    if (group.inGroup) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PlaceArrivals(view: group, times: _times),
          if (!(group.me?.away ?? false)) myAge(context),
        ],
      );
    }
    return FutureBuilder(
      future: _times,
      builder: (context, times) => switch (times.data) {
        null => const SizedBox(height: 40),
        (:final seconds, leftOut: _, needsLift: _) when seconds.isEmpty => const SizedBox.shrink(),
        final times => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(switch (times.seconds.values.single) {
              null => S.noWay(times.leftOut.values.single),
              < 45 => S.placeHere,
              final s => S.placeAway(context.fmt.minutes(Duration(seconds: s.round()))),
            }, style: Theme.of(context).textTheme.titleMedium),
            if (times.needsLift.isNotEmpty) const LateLifts.mine(),
            myAge(context),
          ],
        ),
      },
    );
  }
}
