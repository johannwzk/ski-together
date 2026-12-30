import 'package:material_ui/material_ui.dart';

import '../common/avatar.dart';
import '../strings.dart';
import 'friend_message.dart';
import 'friend_status.dart';
import 'friend_tile.dart';

/// Who has the panel to themself, with the way back to the group.
class FriendHeader extends StatelessWidget {
  const FriendHeader({super.key, required this.now, required this.onBack, this.onMore});

  final FriendNow now;
  final VoidCallback onBack;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final member = now.member;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 8, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: S.back,
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          const SizedBox(width: 4),
          Avatar(name: member.name, color: member.color, faded: now.isFaded),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.name,
                  style: text.titleLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                FriendStatus(now),
                FriendHint(now),
                FriendMessage(member),
              ],
            ),
          ),
          if (onMore != null)
            IconButton(
              tooltip: S.more,
              onPressed: onMore,
              icon: const Icon(Icons.more_horiz_rounded),
            ),
        ],
      ),
    );
  }
}
