import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/avatar.dart';
import '../common/busy_button.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'tell_errors.dart';

/// What an admin can do about somebody in the group.
Future<void> showMember(BuildContext context, String id) =>
    showSkiSheet<void>(context, (_) => MemberSheet(id: id));

class MemberSheet extends StatelessWidget {
  const MemberSheet({super.key, required this.id});

  final String id;

  Future<void> _change(BuildContext context, Future<void> Function() change) async {
    final done = await tellErrors(context, change, notFound: 'member_gone');
    if (done && context.mounted) Navigator.pop(context);
  }

  Future<void> _remove(BuildContext context, Member m) async {
    final group = context.services.group;
    final sure = await confirm(
      context,
      title: S.removeTitle(m.name),
      text: S.removeText,
      action: S.remove,
      keep: S.cancel,
      dangerous: true,
    );
    if (sure && context.mounted) await _change(context, () => group.removeMember(m.id));
  }

  @override
  Widget build(BuildContext context) {
    final group = context.services.group;
    return ValueListenableBuilder(
      valueListenable: group.view,
      builder: (context, view, _) {
        final m = view.others.where((m) => m.id == id).firstOrNull;
        if (m == null) return const SheetHeader(S.memberGone);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetHeader(
              m.name,
              text: memberRole(m),
              leading: Avatar(name: m.name, color: m.color, faded: m.away, size: 52),
            ),
            if (!m.follower) ...[
              BusyButton(
                label: m.away ? S.countIn : S.leaveOut,
                onPressed: () => _change(context, () => group.setMemberAway(id, !m.away)),
              ),
              const SizedBox(height: 6),
              Text(
                m.away ? S.countInText : S.leaveOutText,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 18),
            ],
            BusyButton(
              label: m.admin ? S.dropAdmin : S.makeAdmin,
              quiet: true,
              onPressed: () => _change(context, () => group.setAdmin(id, !m.admin)),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () => _remove(context, m),
              style: OutlinedButton.styleFrom(
                foregroundColor: context.colors.danger,
                side: BorderSide(color: context.colors.danger, width: 1.5),
              ),
              child: const Text(S.removeMember),
            ),
          ],
        );
      },
    );
  }
}

/// What sets a member apart from the others, or null.
String? memberRole(Member m) => m.admin
    ? S.admin
    : m.follower
    ? S.follower
    : null;
