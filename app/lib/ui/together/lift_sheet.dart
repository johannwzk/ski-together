import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/measure_text.dart';
import '../common/profile_chart.dart';
import '../common/sheets.dart';
import '../format.dart';
import '../route/route_here_button.dart';
import '../services.dart';
import '../strings.dart';

class LiftSheet extends StatelessWidget {
  const LiftSheet({super.key, required this.lift, required this.onRoute});

  final Lift lift;
  final VoidCallback onRoute;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final text = Theme.of(context).textTheme;
    final estimate = context.services.mapData.liftEstimate(lift);
    final type = S.liftTypes[lift.type]!;
    final title = liftTitle(lift);
    final seats = lift.occupancy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          title,
          text: [
            if (title != type) type,
            if (seats != null) lift.type == LiftType.chairLift ? S.seats(seats) : S.persons(seats),
          ].join(', '),
        ),
        StatRow([
          Stat(S.rideTime, fmt.exact(Duration(seconds: estimate.seconds)), size: 38),
          Stat(S.vertical, fmt.ele(lift.verticalM), size: 38),
          Stat(S.length, fmt.distance(lineLengthM(lift.line)), size: 38),
        ]),
        const SizedBox(height: 6),
        Text(S.rideTimeSource(estimate), style: text.bodySmall),
        const SizedBox(height: 18),
        RouteHereButton(onPressed: onRoute),
        const SizedBox(height: 22),
        if (lift.line.every((p) => p.ele != null)) ...[
          Text(S.heightProfile, style: text.titleSmall),
          const SizedBox(height: 10),
          ProfileChart.ofLine(lift.line),
        ],
      ],
    );
  }
}
