import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../services.dart';
import 'friend_tile.dart';
import 'member_sheet.dart';

/// Who needs help or may need it, right below the recording buttons, wherever the panel is.
class InNeed extends StatelessWidget {
  const InNeed({super.key, required this.members, required this.me, required this.onFollow});

  final List<Member> members;
  final GeoPoint? me;
  final void Function(String id) onFollow;

  @override
  Widget build(BuildContext context) {
    final admin = context.services.group.view.value.me?.admin ?? false;
    return Column(
      children: [
        for (final m in members)
          FriendTile(
            member: m,
            from: me,
            onTap: () => onFollow(m.id),
            onLongPress: admin ? () => showMember(context, m.id) : null,
          ),
      ],
    );
  }
}
