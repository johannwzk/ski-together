import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/avatar.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'friend_message.dart';
import 'friend_status.dart';

/// One friend: who, doing what, and when they are done with it.
class FriendTile extends StatelessWidget {
  const FriendTile({
    super.key,
    required this.member,
    this.from,
    this.onTap,
    this.onLongPress,
    this.inset = 20,
  });

  final Member member;

  /// Own position, for the distance.
  final GeoPoint? from;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Space at the sides, none where there is some already.
  final double inset;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final now = FriendNow(
      member,
      context.services.mapData,
      context.fmt,
      group: context.services.group.view.value.group,
    );
    return InkWell(
      onTap: now.forecast == null && !now.needsHelp ? null : onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: inset, vertical: 9),
        child: Row(
          children: [
            Avatar(member, faded: now.isFaded, size: 46),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    member.name,
                    style: text.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  FriendStatus(now),
                  FriendHint(now),
                  FriendMessage(member),
                ],
              ),
            ),
            const SizedBox(width: 10),
            _end(context, now),
          ],
        ),
      ),
    );
  }

  /// The time to the end of the lift or piste, else how far away they are.
  Widget _end(BuildContext context, FriendNow now) {
    final text = Theme.of(context).textTheme;
    final at = now.needsHelp ? helpPlace(member)?.geo : now.forecast?.point;
    if (at == null || (member.away && !now.needsHelp)) return const SizedBox();
    if (now.timeLeft case final time? when !now.needsHelp) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text('$time', style: text.titleMedium),
          Text(now.forecast!.lift != null ? S.toTheTop : S.toTheBottom, style: text.bodySmall),
        ],
      );
    }
    // Nobody knows how far it is to somebody who was there long ago.
    if (from == null || now.isFaded) return const SizedBox();
    return Text(S.away('${context.fmt.distance(distanceM(from!, at))}'), style: text.bodySmall);
  }
}

/// What they are doing, dark enough for bright sun as long as it holds.
class FriendStatus extends StatelessWidget {
  const FriendStatus(this.now, {super.key});

  final FriendNow now;

  @override
  Widget build(BuildContext context) => Text(
    now.status,
    style: Theme.of(context).textTheme.bodyMedium!.copyWith(
      fontWeight: FontWeight.w500,
      color: now.needsHelp
          ? context.colors.danger
          : now.isFaded
          ? context.colors.soft
          : context.colors.ink,
    ),
  );
}

/// A possible accident, a low battery, or how long nothing was heard.
class FriendHint extends StatelessWidget {
  const FriendHint(this.now, {super.key});

  final FriendNow now;

  @override
  Widget build(BuildContext context) {
    final hint = now.hint;
    if (hint == null) return const SizedBox();
    return Text(
      hint.text,
      style: Theme.of(context).textTheme.bodySmall!
          .copyWith(color: hint.urgent ? context.colors.danger : null),
    );
  }
}
