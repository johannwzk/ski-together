import 'package:material_ui/material_ui.dart';

import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import 'tell_errors.dart';

/// Sit out, hide from the group, or leave it.
class GroupSheet extends StatelessWidget {
  const GroupSheet({super.key});

  Future<void> _leave(BuildContext context) async {
    final group = context.services.group;
    final sure = await confirm(
      context,
      title: S.leaveTitle,
      text: S.leaveText,
      action: S.leave,
      keep: S.cancel,
      dangerous: true,
    );
    if (!sure) return;
    await group.leave();
    if (context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: context.services.group.view,
    builder: (context, view, _) {
      final group = view.group;
      if (group == null) return const SizedBox.shrink();
      final fmt = context.fmt;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(
            group.name,
            text: [S.groupEnds(fmt.lastNight(group.expiresAt)), ?view.server?.host].join('\n'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: view.me?.away ?? false,
            onChanged: (away) => tellErrors(context, () => context.services.group.setAway(away)),
            title: const Text(S.sitOut),
            subtitle: const Text(S.sitOutText),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: view.me?.paused ?? false,
            onChanged: (hide) =>
                tellErrors(context, () => context.services.group.setSharingPaused(hide)),
            title: const Text(S.hideMe),
            subtitle: const Text(S.hideMeText),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => _leave(context),
            icon: const Icon(Icons.logout_rounded),
            label: const Text(S.leaveGroup),
          ),
        ],
      );
    },
  );
}
