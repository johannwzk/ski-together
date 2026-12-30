import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../clock.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';

/// What each message looks like in a list and beside a friend.
IconData messageIcon(MessageKind kind) => switch (kind) {
  MessageKind.waiting => Icons.hourglass_bottom_rounded,
  MessageKind.onBreak => Icons.free_breakfast_outlined,
  MessageKind.goingOn => Icons.downhill_skiing_rounded,
  MessageKind.comeToMe => Icons.place_outlined,
  MessageKind.onMyWay => Icons.directions_run_rounded,
};

/// What somebody said last; nothing once it no longer counts.
GroupMessage? currentMessage(Member? member) {
  final message = member?.message;
  return message == null || message.isOver(uiNow()) ? null : message;
}

/// What a friend said last, and how long ago.
class FriendMessage extends StatelessWidget {
  const FriendMessage(this.member, {super.key});

  final Member member;

  @override
  Widget build(BuildContext context) {
    final message = currentMessage(member);
    if (message == null) return const SizedBox();
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(messageIcon(message.kind), size: 20, color: context.colors.ink),
          const SizedBox(width: 6),
          Expanded(
            child: Text.rich(
              TextSpan(
                text: S.messages[message.kind],
                style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w600),
                children: [
                  // As one word: it goes to the next line as a whole.
                  TextSpan(
                    text: '  ${context.fmt.ago(message.at).replaceAll(' ', '\u00a0')}',
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
