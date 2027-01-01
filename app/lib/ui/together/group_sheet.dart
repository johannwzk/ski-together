import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../clock.dart';
import '../common/avatar.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'edit_group_sheet.dart';
import 'invite_sheet.dart';
import 'member_sheet.dart';
import 'tell_errors.dart';

/// Sit out or hide, see who is in the group, leave it. Admins also manage it here.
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

  Future<void> _end(BuildContext context, String name) async {
    final group = context.services.group;
    final sure = await confirm(
      context,
      title: S.endTitle(name),
      text: S.endText,
      action: S.endGroup,
      keep: S.cancel,
      dangerous: true,
    );
    if (!sure || !context.mounted) return;
    if (await tellErrors(context, group.endGroup) && context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: context.services.group.view,
    builder: (context, view, _) {
      final group = view.group;
      if (group == null) return const SizedBox.shrink();
      final fmt = context.fmt;
      final admin = view.me?.admin ?? false;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(
            group.name,
            text: [
              if (group.expiresAt.isAfter(uiNow())) S.groupEnds(fmt.lastNight(group.expiresAt)),
              ?view.server?.host,
            ].join('\n'),
            trailing: admin
                ? IconButton(
                    tooltip: S.editGroup,
                    onPressed: () =>
                        showSkiSheet<void>(context, (_) => EditGroupSheet(group: group)),
                    icon: const Icon(Icons.edit_outlined),
                  )
                : null,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: view.me?.away ?? false,
            onChanged: (away) => tellErrors(context, () => context.services.group.setAway(away)),
            title: Text(S.sitOut),
            subtitle: Text(S.sitOutText),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: view.me?.paused ?? false,
            onChanged: (hide) =>
                tellErrors(context, () => context.services.group.setSharingPaused(hide)),
            title: Text(S.hideMe),
            subtitle: Text(S.hideMeText),
          ),
          const SizedBox(height: 14),
          for (final m in group.members)
            _Person(
              member: m,
              me: m.id == view.myId,
              onTap: admin && m.id != view.myId ? () => showMember(context, m.id) : null,
            ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: () => showSkiSheet<void>(context, (_) => const InviteSheet()),
            icon: const Icon(Icons.person_add_alt_1_outlined),
            label: Text(S.inviteTitle),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _leave(context),
            icon: const Icon(Icons.logout_rounded),
            label: Text(S.leaveGroup),
          ),
          if (admin) ...[
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => _end(context, group.name),
              style: TextButton.styleFrom(foregroundColor: context.colors.danger),
              child: Text(S.endGroup),
            ),
          ],
        ],
      );
    },
  );
}

class _Person extends StatelessWidget {
  const _Person({required this.member, required this.me, required this.onTap});

  final Member member;
  final bool me;

  /// Null for who cannot be managed.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final role = memberRole(member);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      minTileHeight: 56,
      onTap: onTap,
      leading: Avatar(name: member.name, color: member.color, faded: member.away, size: 38),
      title: Text(me ? S.you : member.name),
      subtitle: role == null ? null : Text(role),
      trailing: onTap == null ? null : Icon(Icons.more_vert_rounded, color: context.colors.soft),
    );
  }
}
