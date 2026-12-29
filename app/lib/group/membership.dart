import 'package:ski_core/ski_core.dart';

import '../data/database.dart';

/// The group this phone belongs to, shared by the screens and the recorder.
class StoredMembership {
  const StoredMembership({
    required this.server,
    required this.memberId,
    required this.token,
    required this.group,
    this.updatedAt,
    this.sharingPaused = false,
  });

  final Uri server;
  final String memberId;
  final String token;
  final GroupState group;
  final DateTime? updatedAt;
  final bool sharingPaused;

  static const _key = 'membership';

  static StoredMembership? read(AppDb db) {
    final j = db.getJson(_key) as Map<String, Object?>?;
    if (j == null) return null;
    final m = Membership.fromJson(j);
    final at = j['updatedAt'] as int?;
    return StoredMembership(
      server: Uri.parse(j['server']! as String),
      memberId: m.memberId,
      token: m.token,
      group: m.group,
      updatedAt: at == null ? null : DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
      sharingPaused: j['sharingPaused'] as bool? ?? false,
    );
  }

  /// The recorder hears of a new end first when no screen is open.
  static void setExpiry(AppDb db, String token, DateTime expiresAt) => db.transaction(() {
    final m = read(db);
    if (m == null || m.token != token) return;
    final group = {...m.group.toJson(), 'expiresAt': expiresAt.millisecondsSinceEpoch};
    m.copyWith(group: GroupState.fromJson(group)).write(db);
  });

  static void clear(AppDb db) => db.putJson(_key, null);

  void write(AppDb db) => db.putJson(_key, {
    ...Membership(memberId: memberId, token: token, group: group).toJson(),
    'server': server.toString(),
    'updatedAt': updatedAt?.millisecondsSinceEpoch,
    'sharingPaused': sharingPaused,
  });

  StoredMembership copyWith({GroupState? group, DateTime? updatedAt, bool? sharingPaused}) =>
      StoredMembership(
        server: server,
        memberId: memberId,
        token: token,
        group: group ?? this.group,
        updatedAt: updatedAt ?? this.updatedAt,
        sharingPaused: sharingPaused ?? this.sharingPaused,
      );
}
