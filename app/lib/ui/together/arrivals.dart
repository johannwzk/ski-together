import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/avatar.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'late_lifts.dart';
import 'meeting.dart';

/// Each person with the minutes they need to get to a place.
class Arrivals extends StatelessWidget {
  const Arrivals({super.key, required this.view, required this.seconds});

  final GroupView view;

  /// By member id; null for somebody who cannot get there.
  final Map<String, double?> seconds;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 18,
    runSpacing: 12,
    children: [
      for (final m in view.group?.members ?? const <Member>[])
        if (seconds.containsKey(m.id))
          _Arrival(member: m, me: m.id == view.myId, seconds: seconds[m.id]),
    ],
  );
}

/// The same for one place, once the times are known, and what speaks against it.
class PlaceArrivals extends StatelessWidget {
  const PlaceArrivals({super.key, required this.view, required this.times});

  final GroupView view;
  final Future<PlaceTimes>? times;

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: times,
    builder: (context, found) => switch (found.data) {
      null => const SizedBox(height: 40),
      final times => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Arrivals(view: view, seconds: times.seconds),
          LateLifts(view: view, ids: times.needsLift),
        ],
      ),
    },
  );
}

class _Arrival extends StatelessWidget {
  const _Arrival({required this.member, required this.me, required this.seconds});

  final Member member;
  final bool me;
  final double? seconds;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final time = switch (seconds) {
      null => S.noRoute,
      < 45 => S.alreadyThere,
      final s => context.fmt.minutes(Duration(seconds: s.round())),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Avatar(name: member.name, color: member.color, size: 34),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(time, style: text.titleSmall!.copyWith(height: 1.15)),
            Text(
              me ? S.you : shortName(member.name),
              style: text.labelSmall!.copyWith(color: context.colors.soft, height: 1.2),
            ),
          ],
        ),
      ],
    );
  }
}
