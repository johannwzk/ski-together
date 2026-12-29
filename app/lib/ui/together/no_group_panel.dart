import 'package:material_ui/material_ui.dart';

import '../common/height_reporter.dart';
import '../common/sheets.dart';
import '../recording/issues.dart';
import '../route/route_tile.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'enter_group.dart';
import 'join_group_sheet.dart';
import 'offline_map_row.dart';

/// What the panel offers to somebody who skis alone so far.
class NoGroupPanel extends StatelessWidget {
  const NoGroupPanel({
    super.key,
    required this.issues,
    required this.onFirstHeight,
    this.lostGroup,
    this.lostGroupOver = false,
  });

  final RecordingIssues issues;

  /// The group that has just ended, or that this person was removed from.
  final String? lostGroup;

  /// It reached its end, so nobody needs to wonder why it is gone.
  final bool lostGroupOver;

  /// Height of what should be seen without pulling the panel up.
  final ValueChanged<double> onFirstHeight;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final lost = lostGroup;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HeightReporter(
          onHeight: onFirstHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const RouteTile(),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 4,
                  children: [
                    Text(
                      lost == null
                          ? S.noGroupTitle
                          : lostGroupOver
                          ? S.groupOverTitle(lost)
                          : S.lostGroupTitle(lost),
                      style: text.titleLarge,
                    ),
                    Text(
                      lost == null
                          ? S.noGroupText
                          : lostGroupOver
                          ? S.groupOverText
                          : S.lostGroupText,
                      style: text.bodyMedium!.copyWith(color: context.colors.soft),
                    ),
                  ],
                ),
              ),
              const OfflineMapRow(),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              FilledButton(
                onPressed: () => createGroup(context, issues),
                child: const Text(S.createGroup),
              ),
              OutlinedButton(
                onPressed: () => showSkiSheet<void>(context, (_) => const JoinGroupSheet()),
                child: const Text(S.joinGroup),
              ),
              const PlanRouteButton(),
            ],
          ),
        ),
      ],
    );
  }
}
