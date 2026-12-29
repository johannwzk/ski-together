import 'package:material_ui/material_ui.dart';

import '../common/sheets.dart';
import '../recording/issues.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'enter_group.dart';
import 'join_group_sheet.dart';

/// What the panel offers to somebody who skis alone so far.
class NoGroupPanel extends StatelessWidget {
  const NoGroupPanel({super.key, required this.issues, this.lostGroup});

  final RecordingIssues issues;

  /// The group that has just ended, or that this person was removed from.
  final String? lostGroup;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final lost = lostGroup;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(lost == null ? S.noGroupTitle : S.lostGroupTitle(lost), style: text.titleLarge),
          const SizedBox(height: 4),
          Text(
            lost == null ? S.noGroupText : S.lostGroupText,
            style: text.bodyMedium!.copyWith(color: context.colors.soft),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () => createGroup(context, issues),
            child: const Text(S.createGroup),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => showSkiSheet<void>(context, (_) => const JoinGroupSheet()),
            child: const Text(S.joinGroup),
          ),
        ],
      ),
    );
  }
}
