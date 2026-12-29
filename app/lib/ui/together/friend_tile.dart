import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/avatar.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'friend_status.dart';

/// One friend: who, doing what, how far away.
class FriendTile extends StatelessWidget {
  const FriendTile({super.key, required this.member, this.from, this.onTap, this.onLongPress});

  final Member member;

  /// Own position, for the distance.
  final GeoPoint? from;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final p = member.position;
    final faded = member.away || (p == null ? !member.follower : isOld(p));
    final battery = p?.battery;
    return InkWell(
      onTap: p == null ? null : onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
        child: Row(
          children: [
            Avatar(name: member.name, color: member.color, faded: faded, size: 46),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(member.name, style: text.titleMedium, maxLines: 1),
                  Text(
                    friendStatus(member, context.services.mapData, context.fmt),
                    style: text.bodyMedium!.copyWith(color: context.colors.soft),
                  ),
                  if (battery != null && battery <= lowBattery && !faded)
                    Text(
                      S.lowBattery(battery),
                      style: text.bodySmall!.copyWith(color: context.colors.danger),
                    ),
                ],
              ),
            ),
            if (p != null && from != null) ...[
              const SizedBox(width: 10),
              Text('${context.fmt.distance(distanceM(from!, p.geo))}', style: text.titleSmall),
            ],
          ],
        ),
      ),
    );
  }
}
