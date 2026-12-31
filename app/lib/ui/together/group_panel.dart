import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../../group/group_notices.dart';
import '../clock.dart';
import '../common/height_reporter.dart';
import '../common/sheets.dart';
import '../route/route_tile.dart';
import '../services.dart';
import '../settings/hardest_piste.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'friend_message.dart';
import 'friend_status.dart';
import 'friend_tile.dart';
import 'group_sheet.dart';
import 'invite_sheet.dart';
import 'meet_title.dart';
import 'member_sheet.dart';
import 'message_sheet.dart';
import 'offline_map_row.dart';
import 'suggestions_sheet.dart';
import 'tell_errors.dart';

/// The group in the panel: its name, where to meet, and who is where.
class GroupPanel extends StatelessWidget {
  const GroupPanel({
    super.key,
    required this.view,
    required this.me,
    required this.onFollow,
    required this.onMeet,
    required this.onFirstHeight,
  });

  final GroupView view;
  final GeoPoint? me;

  /// Somebody was chosen to be watched.
  final void Function(String id) onFollow;
  final VoidCallback onMeet;

  /// Height of what should be seen without pulling the panel up.
  final ValueChanged<double> onFirstHeight;

  /// People whose position is fresh come first, who sits out last.
  List<Member> get _friends => view.others.toList()
    ..sort((a, b) {
      int rank(Member m) => switch (m.position) {
        _ when m.away => 3,
        null => 2,
        final p => isOld(p) ? 1 : 0,
      };
      final byRank = rank(a) - rank(b);
      return byRank != 0 ? byRank : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

  /// What it matters most to know about myself. One at a time, since the friends
  /// are what the panel is for.
  Widget? _note(BuildContext context) {
    final group = context.services.group;
    final said = currentMessage(view.me);
    if (view.link == GroupLink.offline) {
      return _Note(S.offline(context.fmt.ago(view.updatedAt!)), icon: Icons.cloud_off_rounded);
    }
    if (view.me?.paused ?? false) {
      return _Note(
        S.youPaused,
        icon: Icons.visibility_off_outlined,
        action: S.showMe,
        onAction: () => tellErrors(context, () => group.setSharingPaused(false)),
      );
    }
    if (view.me?.away ?? false) {
      return _Note(
        S.youSitOut,
        icon: Icons.free_breakfast_outlined,
        action: S.joinInAgain,
        onAction: () => tellErrors(context, () => group.setAway(false)),
      );
    }
    if (said != null) {
      return _Note(
        S.youSaid(S.messages[said.kind]!),
        icon: messageIcon(said.kind),
        action: S.takeBack,
        onAction: () => tellErrors(context, group.clearMessage),
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final friends = _friends;
    final status = context.services.recorder.live.value.status;
    final hidden = view.me?.paused ?? false;
    final admin = view.me?.admin ?? false;
    final meet = currentMeet(view.group, uiNow());
    FriendTile tile(Member m) => FriendTile(
      member: m,
      from: me,
      onTap: () => onFollow(m.id),
      onLongPress: admin ? () => showMember(context, m.id) : null,
    );
    final inNeed = friends.where((m) => m.help != null).map(tile).toList();
    final tiles = friends.where((m) => m.help == null).map(tile).toList();
    final first = math.max(0, 2 - inNeed.length);
    final note = _note(context);
    // Has to be answered while there is reception, so it takes the place of the
    // note whenever that is free.
    final mapOnTop = note == null && inNeed.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HeightReporter(
          onHeight: onFirstHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _GroupHeader(
                view: view,
                status: hidden ? null : status,
                onTell: friends.isEmpty || !view.group!.canMessage
                    ? null
                    // Without a position in the group nobody would find me.
                    : () =>
                          showSkiSheet<void>(context, (_) => MessageSheet(me: hidden ? null : me)),
              ),
              // Before all else, so that a small phone shows it too.
              ...inNeed,
              ?note,
              if (mapOnTop) const OfflineMapRow(),
              if (meet != null)
                _MeetTile(meet: meet, view: view, from: me, onTap: onMeet)
              else if (friends.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
                  child: _WhereToMeet(me: me),
                ),
              const RouteTile(),
              ...tiles.take(first),
              if (friends.isEmpty) _Note(S.alone, icon: Icons.person_add_alt_outlined),
            ],
          ),
        ),
        ...tiles.skip(first),
        if (!mapOnTop) const OfflineMapRow(),
        const SizedBox(height: 10),
        if (friends.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: FilledButton(
              onPressed: () => showSkiSheet<void>(context, (_) => const InviteSheet()),
              child: Text(S.inviteTitle),
            ),
          )
        // Seldom wanted once there is a place, so no longer on top.
        else if (meet != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: _WhereToMeet(me: me),
          ),
        const Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 24), child: PlanRouteButton()),
      ],
    );
  }
}

class _WhereToMeet extends StatelessWidget {
  const _WhereToMeet({required this.me});

  final GeoPoint? me;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () async {
      await askHardestPiste(context);
      if (context.mounted) await showSkiSheet<void>(context, (_) => SuggestionsSheet(me: me));
    },
    icon: const Icon(Icons.flag_outlined),
    label: Text(S.whereToMeet),
  );
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.view, required this.status, required this.onTell});

  final GroupView view;

  /// Null while the position is hidden, which the panel says by itself.
  final RecorderStatus? status;

  /// Null when there is nobody to tell, or no way to.
  final VoidCallback? onTell;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final group = view.group!;
    final sub = switch (status) {
      _ when view.link == GroupLink.connecting => S.connecting,
      RecorderStatus.idle => S.youNotSharing,
      RecorderStatus.paused => S.youNotSharingPaused,
      _ => S.headCount(group.members.length),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  group.name,
                  style: text.titleLarge,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  sub,
                  // The one thing left to do after joining.
                  style: status == RecorderStatus.idle
                      ? text.bodyMedium!.copyWith(fontWeight: FontWeight.w500)
                      : text.bodySmall,
                ),
              ],
            ),
          ),
          if (onTell != null)
            IconButton(
              tooltip: S.messageTitle,
              onPressed: onTell,
              icon: const Icon(Icons.chat_bubble_outline_rounded),
            ),
          IconButton(
            tooltip: S.inviteTitle,
            onPressed: () => showSkiSheet<void>(context, (_) => const InviteSheet()),
            icon: const Icon(Icons.person_add_alt_1_outlined),
          ),
          IconButton(
            tooltip: S.more,
            onPressed: () => showSkiSheet<void>(context, (_) => const GroupSheet()),
            icon: const Icon(Icons.more_horiz_rounded),
          ),
        ],
      ),
    );
  }
}

class _MeetTile extends StatelessWidget {
  const _MeetTile({
    required this.meet,
    required this.view,
    required this.from,
    required this.onTap,
  });

  final MeetPoint meet;
  final GroupView view;
  final GeoPoint? from;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final by = view.group!.members.where((m) => m.id == meet.byMemberId).firstOrNull;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Material(
        color: context.colors.sunken,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                const Icon(Icons.flag_rounded, size: 28),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        meetTitle(meet.label),
                        style: text.titleMedium,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (by != null)
                        Text(
                          by.id == view.myId ? S.meetByYou : S.meetBy(by.name),
                          style: text.bodySmall,
                        ),
                    ],
                  ),
                ),
                if (from != null)
                  Text(
                    '${context.fmt.distance(distanceM(from!, meet.geo))}',
                    style: text.titleSmall,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A quiet line with something worth knowing, and a button when it can be changed.
class _Note extends StatelessWidget {
  const _Note(this.text, {required this.icon, this.action, this.onAction});

  final String text;
  final IconData icon;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 6, 12, 6),
    child: Row(
      children: [
        Icon(icon, size: 22, color: context.colors.soft),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: context.colors.soft),
          ),
        ),
        if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
      ],
    ),
  );
}
