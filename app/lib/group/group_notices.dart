import 'package:ski_core/ski_core.dart';

import '../ui/strings.dart';
import '../ui/together/meet_title.dart';
import 'for_today.dart';

enum GroupNoticeKind {
  meet,

  /// Quiet; takes the place of [meet].
  meetCancelled,
  message,
  help,

  /// Quiet; takes the place of [help].
  helpOver,

  /// The friends no longer see my own call for help.
  helpLost,
}

/// A notification about the group.
class GroupNotice {
  const GroupNotice(this.kind, this.title, this.text, {this.memberId, this.at});

  final GroupNoticeKind kind;
  final String title;
  final String text;

  /// Who it is from. Everybody has a notice of their own, and one for calls for
  /// help besides the one for messages.
  final String? memberId;

  /// When it was said, which may be long ago after a time without reception.
  final DateTime? at;
}

/// Where the notices are shown.
abstract interface class GroupNotices {
  /// Takes the place of the one before.
  void show(GroupNotice notice);

  void clear(GroupNoticeKind kind, {String? memberId});
}

/// Something that changed in the group.
class GroupChange {
  const GroupChange._({this.over, this.memberId, this.place, this.notice});

  /// The kind of notice that no longer holds.
  final GroupNoticeKind? over;
  final String? memberId;

  /// Where it leads, and what to tell with the time it takes to get there.
  final GeoPoint? place;
  final GroupNotice Function(Duration? way)? notice;

  void show(GroupNotices on, {Duration? way}) {
    if (over case final over?) on.clear(over, memberId: memberId);
    if (notice case final notice?) on.show(notice(way));
  }
}

/// What is new [after] the group was seen last. Whoever stores the newer state
/// on the phone tells it, a screen or the recorder, so that nothing is told twice
/// and nothing gets lost.
///
/// A call for help is told always, the rest not when somebody is [watching] the
/// map with the friends or sits out.
List<GroupChange> changesIn(
  GroupState before,
  GroupState after, {
  required String myId,
  required DateTime now,
  bool watching = false,
}) {
  final seen = {for (final m in before.members) m.id: m};
  final members = {for (final m in after.members) m.id: m};
  final quiet = watching || (members[myId]?.away ?? false);
  final changes = <GroupChange>[];
  for (final id in {...seen.keys, ...members.keys}..remove(myId)) {
    final was = seen[id], x = members[id];
    if (was?.help?.id != x?.help?.id) {
      final help = x?.help;
      changes.add(
        GroupChange._(
          over: was?.help == null ? null : GroupNoticeKind.help,
          memberId: id,
          place: help?.place,
          notice: x == null
              ? null
              : help == null
              ? (_) => GroupNotice(
                  GroupNoticeKind.helpOver,
                  S.noticeHelpOver(x.name),
                  '',
                  memberId: id,
                  at: now,
                )
              : (way) => helpNotice(x, help, way: way),
        ),
      );
    }
    if (was?.message?.id != x?.message?.id) {
      final message = x?.message;
      final tell = message != null && !quiet && !message.isOver(now);
      changes.add(
        GroupChange._(
          over: was?.message == null ? null : GroupNoticeKind.message,
          memberId: id,
          place: tell ? message.place : null,
          notice: tell ? (way) => messageNotice(x!, message, way: way) : null,
        ),
      );
    }
  }
  // Yesterday's is over without anybody cancelling it.
  final old = currentMeet(before, now), meet = currentMeet(after, now);
  if (!sameMeet(old, meet) || !sameMeet(before.meet, after.meet)) {
    final byMe = meet?.byMemberId == myId;
    final tell = !quiet && !byMe;
    changes.add(
      GroupChange._(
        over: before.meet == null ? null : GroupNoticeKind.meet,
        place: tell ? meet?.geo : null,
        notice: !tell || sameMeet(old, meet)
            ? null
            : meet == null
            ? (_) => GroupNotice(
                GroupNoticeKind.meetCancelled,
                S.noticeMeetCancelled,
                _name(old!) ?? '',
              )
            : (way) =>
                  meetNotice(meet, members[meet.byMemberId]?.name, moved: old != null, way: way),
      ),
    );
  }
  return changes;
}

/// Takes away what was told about a group I am no longer in.
void clearNotices(GroupNotices on, GroupState group) {
  for (final m in group.members) {
    if (m.message != null) on.clear(GroupNoticeKind.message, memberId: m.id);
    if (m.help != null) on.clear(GroupNoticeKind.help, memberId: m.id);
  }
  if (group.meet != null) on.clear(GroupNoticeKind.meet);
}

/// The meeting point, unless it is yesterday's. The server never ends one.
MeetPoint? currentMeet(GroupState? group, DateTime now) => switch (group?.meet) {
  final meet? when isForToday(meet.at ?? meet.setAt, now) => meet,
  _ => null,
};

/// The same place under the same name; setting it once more is no news.
bool sameMeet(MeetPoint? a, MeetPoint? b) => a?.geo == b?.geo && a?.label == b?.label;

GroupNotice meetNotice(MeetPoint meet, String? by, {bool moved = false, Duration? way}) =>
    GroupNotice(
      GroupNoticeKind.meet,
      S.noticeMeet(by, _name(meet), moved: moved),
      _time(way) ?? S.noticeMeetTap,
    );

GroupNotice messageNotice(Member by, GroupMessage message, {Duration? way}) => GroupNotice(
  GroupNoticeKind.message,
  S.noticeMessage(by.name, message.kind),
  _time(way) ?? S.noticeMemberTap,
  memberId: by.id,
  at: message.at,
);

GroupNotice helpNotice(Member by, HelpCall help, {Duration? way}) => GroupNotice(
  GroupNoticeKind.help,
  S.noticeHelp(by.name),
  help.place == null ? S.noticeHelpNoPlace : _time(way) ?? S.noticeMemberTap,
  memberId: by.id,
  at: help.at,
);

GroupNotice helpLostNotice() =>
    GroupNotice(GroupNoticeKind.helpLost, S.noticeHelpLost, S.noticeHelpLostText);

/// Null when the way is not known, or there already.
String? _time(Duration? way) => switch (((way?.inSeconds ?? 0) / 60).ceil()) {
  0 => null,
  final minutes when minutes < 60 => S.noticeMeetTime('$minutes min'),
  final minutes => S.noticeMeetTime('${minutes ~/ 60} h ${minutes % 60} min'),
};

/// Null for places without a name of their own.
String? _name(MeetPoint meet) => switch (meet.label.trim()) {
  final label when label.isEmpty || label == sentTexts.meetPoint => null,
  final label => meetTitle(label),
};
