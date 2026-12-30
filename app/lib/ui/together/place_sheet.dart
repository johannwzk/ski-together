import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/sheets.dart';
import '../format.dart';
import '../map/place_sign.dart';
import '../route/route_here_button.dart';
import '../services.dart';
import '../strings.dart';
import 'arrivals.dart';
import 'late_lifts.dart';
import 'meet_button.dart';
import 'meet_title.dart';
import 'meeting.dart';

/// A hut that was tapped: how long it takes to get there, and "Meet here".
class PlaceSheet extends StatefulWidget {
  const PlaceSheet({super.key, required this.place, required this.me, required this.onRoute});

  final SkiPlace place;
  final GeoPoint? me;
  final VoidCallback onRoute;

  @override
  State<PlaceSheet> createState() => _PlaceSheetState();
}

class _PlaceSheetState extends State<PlaceSheet> {
  Future<PlaceTimes>? _arrivals;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _arrivals ??= Meeting.of(context.services, widget.me).arrivals(widget.place.point);
  }

  @override
  Widget build(BuildContext context) {
    final place = widget.place;
    final group = context.services.group.view.value;
    final kind = S.placeKinds[place.kind]!;
    final ele = place.point.ele;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          placeTitle(place),
          leading: Icon(placeIcon(place.kind), size: 28),
          text: [
            if (place.name != null) kind,
            if (ele != null) context.fmt.ele(ele).toString(),
          ].join(', '),
        ),
        if (group.inGroup)
          PlaceArrivals(view: group, times: _arrivals)
        else
          FutureBuilder(
            future: _arrivals,
            builder: (context, times) => switch (times.data) {
              null => const SizedBox(height: 40),
              (:final seconds, leftOut: _, needsLift: _) when seconds.isEmpty =>
                const SizedBox.shrink(),
              final times => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(switch (times.seconds.values.single) {
                    null => S.noWay(times.leftOut.values.single),
                    < 45 => S.placeHere,
                    final s => S.placeAway(context.fmt.minutes(Duration(seconds: s.round()))),
                  }, style: Theme.of(context).textTheme.titleMedium),
                  if (times.needsLift.isNotEmpty) const LateLifts.mine(),
                ],
              ),
            },
          ),
        if (group.inGroup && place.kind != PlaceKind.toilets) ...[
          const SizedBox(height: 20),
          MeetButton(
            at: place.point,
            label: () => placeTitle(place, texts: sentTexts),
          ),
          const SizedBox(height: 12),
          RouteHereButton(onPressed: widget.onRoute),
        ] else ...[
          const SizedBox(height: 20),
          RouteHereButton(onPressed: widget.onRoute, main: true),
        ],
      ],
    );
  }
}
