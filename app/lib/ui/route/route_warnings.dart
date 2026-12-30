import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../services.dart';
import '../together/late_lifts.dart';
import 'route_mark.dart';

/// What speaks against a route: pistes harder than I like, or lifts that are
/// about to close. Nothing when all is well.
class RouteWarnings extends StatelessWidget {
  const RouteWarnings(this.plan, {super.key});

  final RoutePlan plan;

  @override
  Widget build(BuildContext context) {
    final hard = plan.aboveLimitM(context.settings.maxDifficulty).entries.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hard != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: HardNote(
              difficulty: hard.key,
              metres: hard.value,
              ungroomed: plan.skiRoutesUngroomed,
            ),
          ),
        if (plan.liftCount > 0) const LateLifts.mine(),
      ],
    );
  }
}
