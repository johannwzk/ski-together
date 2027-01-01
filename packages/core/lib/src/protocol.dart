/// Wire format between app and group server. See docs/PROTOCOL.md.
///
/// All times are UTC milliseconds since epoch. Readers ignore unknown fields and
/// unknown message types, so either side can be newer than the other.
library;

import 'geo.dart';
import 'pace.dart';
import 'ski_map.dart';

const int protocolVersion = 1;

double? _d(Object? v) => (v as num?)?.toDouble();
DateTime? _t(Object? v) =>
    v == null ? null : DateTime.fromMillisecondsSinceEpoch((v as num).toInt(), isUtc: true);
Map<String, Object?> _clean(Map<String, Object?> m) => m..removeWhere((_, v) => v == null);

/// What a member is doing right now.
enum ActivityKind {
  lift,
  run,
  rest,
  unknown;

  static ActivityKind parse(Object? code) =>
      values.firstWhere((k) => k.name == code, orElse: () => unknown);
}

class Activity {
  const Activity({
    required this.kind,
    this.featureId,
    this.featureName,
    this.since,
    this.down = false,
  });

  final ActivityKind kind;

  /// Lift or piste id from the ski map.
  final String? featureId;
  final String? featureName;
  final DateTime? since;

  /// Riding the lift down. Older apps do not say so, see [ridesDown].
  final bool down;

  Map<String, Object?> toJson() => _clean({
    'kind': kind.name,
    'featureId': featureId,
    'featureName': featureName,
    'since': since?.millisecondsSinceEpoch,
    'down': down ? true : null,
  });

  static Activity fromJson(Map<String, Object?> j) => Activity(
    kind: ActivityKind.parse(j['kind']),
    featureId: j['featureId'] as String?,
    featureName: j['featureName'] as String?,
    since: _t(j['since']),
    down: j['down'] == true,
  );
}

/// A member's newest position. The server keeps only the newest one.
class LivePosition {
  const LivePosition({
    required this.lat,
    required this.lon,
    required this.time,
    this.ele,
    this.speed,
    this.accuracy,
    this.battery,
    this.activity,
    this.pace,
    this.batterySaver = false,
    this.possibleAccident = false,
  });

  final double lat;
  final double lon;
  final DateTime time;
  final double? ele;
  final double? speed;
  final double? accuracy;

  /// Phone battery, 0 to 100.
  final int? battery;
  final Activity? activity;

  /// How fast this person usually skis, see [learnPace]. The phones of the others
  /// need it to work out when everyone arrives. Null when not known.
  final double? pace;

  /// The battery saver of this phone stops the GPS together with the screen, so the next
  /// position may be long in coming.
  final bool batterySaver;

  /// This person was riding, had a hard knock and has not moved since. Only a guess of the
  /// phone, see [GroupState.possibleAccident].
  final bool possibleAccident;

  GeoPoint get geo => GeoPoint(lat, lon, ele);

  Map<String, Object?> toJson() => _clean({
    'lat': lat,
    'lon': lon,
    'time': time.millisecondsSinceEpoch,
    'ele': ele,
    'speed': speed,
    'accuracy': accuracy,
    'battery': battery,
    'activity': activity?.toJson(),
    'pace': pace,
    'batterySaver': batterySaver ? true : null,
    'possibleAccident': possibleAccident ? true : null,
  });

  static LivePosition fromJson(Map<String, Object?> j) => LivePosition(
    lat: _d(j['lat'])!,
    lon: _d(j['lon'])!,
    time: _t(j['time'])!,
    ele: _d(j['ele']),
    speed: _d(j['speed']),
    accuracy: _d(j['accuracy']),
    battery: (j['battery'] as num?)?.toInt(),
    activity: j['activity'] == null
        ? null
        : Activity.fromJson((j['activity'] as Map).cast<String, Object?>()),
    pace: _d(j['pace'])?.clamp(minPace, maxPace),
    batterySaver: j['batterySaver'] == true,
    possibleAccident: j['possibleAccident'] == true,
  );
}

/// What one tap tells the whole group.
enum MessageKind {
  waiting,
  onBreak,
  goingOn,
  comeToMe,

  /// An answer, for example to a [HelpCall].
  onMyWay,
}

/// The newest thing a member told the group. The server drops it after [lifetime], and
/// what somebody says who stays where they are as soon as they ski on.
class GroupMessage {
  const GroupMessage({required this.id, required this.kind, required this.at, this.place});

  /// An answer to a call for help counts for this long too, while the call lasts.
  static const longest = Duration(minutes: 30);

  final String id;
  final MessageKind kind;
  final DateTime at;

  /// Where the person was, with [MessageKind.comeToMe].
  final GeoPoint? place;

  /// Whether the person stays where they are, so that it is over when they ski on.
  bool get staying => switch (kind) {
    MessageKind.waiting || MessageKind.onBreak || MessageKind.comeToMe => true,
    MessageKind.goingOn || MessageKind.onMyWay => false,
  };

  Duration get lifetime => staying ? longest : const Duration(minutes: 5);

  /// Phones without reception keep it for longer than the server, and so do older servers.
  bool isOver(DateTime now) => now.difference(at) > lifetime;

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'at': at.millisecondsSinceEpoch,
    ..._placeJson(place),
  };

  /// Null for a kind that only newer versions know.
  static GroupMessage? fromJson(Map<String, Object?> j) {
    final kind = MessageKind.values.asNameMap()[j['kind']];
    return kind == null
        ? null
        : GroupMessage(id: j['id'] as String, kind: kind, at: _t(j['at'])!, place: _placeOf(j));
  }
}

/// A member needs help. It reaches the group only, not the rescue service. It stays until
/// the member takes it back, at most for [lifetime].
class HelpCall {
  const HelpCall({required this.id, required this.at, this.place, this.accuracy});

  static const lifetime = Duration(hours: 12);

  /// Chosen by the phone, which sends the call again and again until an answer arrives.
  final String id;
  final DateTime at;

  /// Null when the phone did not know where it was.
  final GeoPoint? place;

  /// Of [place], in metres.
  final double? accuracy;

  Map<String, Object?> toJson() => _clean({
    'id': id,
    'at': at.millisecondsSinceEpoch,
    ..._placeJson(place),
    'accuracy': accuracy,
  });

  static HelpCall fromJson(Map<String, Object?> j) => HelpCall(
    id: j['id'] as String,
    at: _t(j['at'])!,
    place: _placeOf(j),
    accuracy: _d(j['accuracy']),
  );
}

Map<String, Object?> _placeJson(GeoPoint? p) =>
    p == null ? const {} : {'lat': p.lat, 'lon': p.lon, 'ele': ?p.ele};

GeoPoint? _placeOf(Map<String, Object?> j) => j['lat'] == null || j['lon'] == null
    ? null
    : GeoPoint(_d(j['lat'])!, _d(j['lon'])!, _d(j['ele']));

class Member {
  const Member({
    required this.id,
    required this.name,
    required this.color,
    this.paused = false,
    this.maxDifficulty = Difficulty.advanced,
    this.admin = false,
    this.follower = false,
    this.awaySince,
    this.message,
    this.help,
    this.position,
    this.lastSeen,
  });

  final String id;
  final String name;

  /// 0xRRGGBB.
  final int color;

  /// The member hides their location for now; [position] is then null.
  final bool paused;

  /// Hardest piste this person is willing to ski; used by meeting suggestions.
  final Difficulty maxDifficulty;

  /// May manage the group: rename and end it, share a route, remove people, make
  /// others admin. A group always has one.
  final bool admin;

  /// Follows in the browser, for example on an iPhone, without recording. Shown to the
  /// others, so that nobody watches unnoticed.
  final bool follower;

  /// Sits out since then: still in the group and on the map, but not counted for meeting
  /// points and arrival times. Set by the person or by an admin.
  final DateTime? awaySince;
  bool get away => awaySince != null;
  final GroupMessage? message;

  /// Set while the person needs help.
  final HelpCall? help;
  final LivePosition? position;
  final DateTime? lastSeen;

  Map<String, Object?> toJson() => _clean({
    'id': id,
    'name': name,
    'color': color,
    'paused': paused,
    'maxDifficulty': maxDifficulty.name,
    'admin': admin ? true : null,
    'follower': follower ? true : null,
    'awaySince': awaySince?.millisecondsSinceEpoch,
    'message': message?.toJson(),
    'help': help?.toJson(),
    'position': position?.toJson(),
    'lastSeen': lastSeen?.millisecondsSinceEpoch,
  });

  static Member fromJson(Map<String, Object?> j) => Member(
    id: j['id'] as String,
    name: j['name'] as String,
    color: (j['color'] as num).toInt(),
    paused: j['paused'] as bool? ?? false,
    maxDifficulty: Difficulty.parse(j['maxDifficulty'] as String?),
    admin: j['admin'] as bool? ?? false,
    follower: j['follower'] as bool? ?? false,
    awaySince: _t(j['awaySince']),
    message: j['message'] == null
        ? null
        : GroupMessage.fromJson((j['message'] as Map).cast<String, Object?>()),
    help: j['help'] == null ? null : HelpCall.fromJson((j['help'] as Map).cast<String, Object?>()),
    position: j['position'] == null
        ? null
        : LivePosition.fromJson((j['position'] as Map).cast<String, Object?>()),
    lastSeen: _t(j['lastSeen']),
  );
}

/// The place the group agreed to meet at.
class MeetPoint {
  const MeetPoint({
    required this.lat,
    required this.lon,
    required this.label,
    required this.byMemberId,
    required this.setAt,
    this.at,
  });

  final double lat;
  final double lon;
  final String label;
  final String byMemberId;
  final DateTime setAt;

  /// Agreed time, if any.
  final DateTime? at;

  GeoPoint get geo => GeoPoint(lat, lon);

  Map<String, Object?> toJson() => _clean({
    'lat': lat,
    'lon': lon,
    'label': label,
    'by': byMemberId,
    'setAt': setAt.millisecondsSinceEpoch,
    'at': at?.millisecondsSinceEpoch,
  });

  static MeetPoint fromJson(Map<String, Object?> j) => MeetPoint(
    lat: _d(j['lat'])!,
    lon: _d(j['lon'])!,
    label: j['label'] as String? ?? '',
    byMemberId: j['by'] as String? ?? '',
    setAt: _t(j['setAt'])!,
    at: _t(j['at']),
  );
}

/// One stop of a [SharedRoute], usually a lift or piste from the ski map.
class RouteStop {
  const RouteStop({required this.lat, required this.lon, required this.label, this.featureId});

  final double lat;
  final double lon;
  final String label;

  /// Lift or piste id from the ski map.
  final String? featureId;

  GeoPoint get geo => GeoPoint(lat, lon);

  Map<String, Object?> toJson() =>
      _clean({'lat': lat, 'lon': lon, 'label': label, 'featureId': featureId});

  static RouteStop fromJson(Map<String, Object?> j) => RouteStop(
    lat: _d(j['lat'])!,
    lon: _d(j['lon'])!,
    label: j['label'] as String? ?? '',
    featureId: j['featureId'] as String?,
  );
}

/// Most stops a [SharedRoute] may have.
const maxRouteStops = 60;

/// A plan for the whole group: where to go, in which order. Every phone finds the way
/// between the stops itself, so that it suits what its owner is willing to ski.
class SharedRoute {
  const SharedRoute({
    required this.name,
    required this.stops,
    required this.byMemberId,
    required this.setAt,
    this.startAt,
    this.people,
  });

  final String name;

  /// Where the route begins, then for each step its lift or piste and the place
  /// where the group leaves it.
  final List<RouteStop> stops;
  final String byMemberId;
  final DateTime setAt;

  /// When the group means to set off, null for right away.
  final DateTime? startAt;

  /// The ids of the members whose route this is, null when it is everybody's.
  final Set<String>? people;

  bool isFor(String memberId) => people?.contains(memberId) ?? true;

  SharedRoute sharedWith(Set<String>? people) => SharedRoute(
    name: name,
    stops: stops,
    byMemberId: byMemberId,
    setAt: setAt,
    startAt: startAt,
    people: people,
  );

  Map<String, Object?> toJson() => {
    'name': name,
    'stops': [for (final s in stops) s.toJson()],
    'by': byMemberId,
    'setAt': setAt.millisecondsSinceEpoch,
    'startAt': ?startAt?.millisecondsSinceEpoch,
    'for': ?people?.toList(),
  };

  static SharedRoute fromJson(Map<String, Object?> j) => SharedRoute(
    name: j['name'] as String? ?? '',
    stops: [
      for (final s in j['stops'] as List) RouteStop.fromJson((s as Map).cast<String, Object?>()),
    ],
    byMemberId: j['by'] as String? ?? '',
    setAt: _t(j['setAt'])!,
    startAt: _t(j['startAt']),
    people: (j['for'] as List?)?.whereType<String>().toSet(),
  );
}

class GroupState {
  const GroupState({
    required this.id,
    required this.name,
    required this.inviteCode,
    required this.expiresAt,
    required this.members,
    this.meet,
    this.route,
    this.canMessage = false,
    this.routesForSome = false,
  });

  final String id;
  final String name;
  final String inviteCode;
  final DateTime expiresAt;
  final List<Member> members;
  final MeetPoint? meet;

  /// The route of the member this state is for. Others may have another one.
  final SharedRoute? route;

  /// Whether the server passes on a [GroupMessage] and a [HelpCall]. Up to 0.3.0 it does not.
  final bool canMessage;

  /// Whether a route can be shared with some of the members. Up to 0.4.1 a server gives it to
  /// everybody.
  final bool routesForSome;

  /// Like [GroupMessage.isOver], but whoever needs help sees for longer who is on the way.
  bool isOver(GroupMessage message, DateTime now) =>
      message.isOver(now) &&
      (message.kind != MessageKind.onMyWay ||
          now.difference(message.at) > GroupMessage.longest ||
          !members.any((m) => m.help != null && !message.at.isBefore(m.help!.at)));

  /// Whether [member] may have had an accident, as far as their phone can tell. Not when
  /// somebody stands with them or the group meets there: then there is a reason to stop, or
  /// somebody is looking after them.
  bool possibleAccident(Member member) {
    final p = member.position;
    if (p == null || !p.possibleAccident || member.help != null) return false;
    bool isHere(GeoPoint other) => distanceM(p.geo, other) < 100;
    if (meet case final meet? when isHere(meet.geo)) return false;
    return !members.any((m) {
      final q = m.position;
      return m.id != member.id &&
          q != null &&
          isHere(q.geo) &&
          (q.speed ?? 0) < 1 &&
          p.time.difference(q.time).inMinutes < 3;
    });
  }

  GroupState withMeet(MeetPoint? meet) => _with(meet, route);

  GroupState withRoute(SharedRoute? route) => _with(meet, route);

  GroupState _with(MeetPoint? meet, SharedRoute? route) => GroupState(
    id: id,
    name: name,
    inviteCode: inviteCode,
    expiresAt: expiresAt,
    members: members,
    meet: meet,
    route: route,
    canMessage: canMessage,
    routesForSome: routesForSome,
  );

  Map<String, Object?> toJson() => _clean({
    'id': id,
    'name': name,
    'inviteCode': inviteCode,
    'expiresAt': expiresAt.millisecondsSinceEpoch,
    'members': [for (final m in members) m.toJson()],
    'meet': meet?.toJson(),
    'route': route?.toJson(),
    'canMessage': canMessage ? true : null,
    'routesForSome': routesForSome ? true : null,
  });

  static GroupState fromJson(Map<String, Object?> j) => GroupState(
    id: j['id'] as String,
    name: j['name'] as String,
    inviteCode: j['inviteCode'] as String,
    expiresAt: _t(j['expiresAt'])!,
    members: [
      for (final m in j['members'] as List) Member.fromJson((m as Map).cast<String, Object?>()),
    ],
    meet: j['meet'] == null ? null : MeetPoint.fromJson((j['meet'] as Map).cast<String, Object?>()),
    route: j['route'] == null
        ? null
        : SharedRoute.fromJson((j['route'] as Map).cast<String, Object?>()),
    canMessage: j['canMessage'] == true,
    routesForSome: j['routesForSome'] == true,
  );
}

/// Answer to creating or joining a group. [token] is this phone's secret.
class Membership {
  const Membership({required this.memberId, required this.token, required this.group});

  final String memberId;
  final String token;
  final GroupState group;

  Map<String, Object?> toJson() => {'memberId': memberId, 'token': token, 'group': group.toJson()};

  static Membership fromJson(Map<String, Object?> j) => Membership(
    memberId: j['memberId'] as String,
    token: j['token'] as String,
    group: GroupState.fromJson((j['group'] as Map).cast<String, Object?>()),
  );
}

/// Anonymous learned ride time of one lift.
class LiftTime {
  const LiftTime({required this.liftId, required this.medianS, required this.count});

  final String liftId;
  final int medianS;
  final int count;

  Map<String, Object?> toJson() => {'liftId': liftId, 'medianS': medianS, 'count': count};

  static LiftTime fromJson(Map<String, Object?> j) => LiftTime(
    liftId: j['liftId'] as String,
    medianS: (j['medianS'] as num).toInt(),
    count: (j['count'] as num).toInt(),
  );
}

/// An invite as carried by a link or QR code: `https://host[:port]/j/CODE`.
///
/// The code sits in the path, so the same link opens a normal web page that
/// explains how to get the app.
class Invite {
  const Invite({required this.server, required this.code});

  /// Server base address without a trailing slash, e.g. `https://ski.example.org`.
  final Uri server;
  final String code;

  Uri get link => server.replace(path: '${server.path}/j/$code');

  /// `skitogether://join?server=...&code=...`, opened by the button on the page.
  Uri get appLink => Uri(
    scheme: 'skitogether',
    host: 'join',
    queryParameters: {'server': server.toString(), 'code': code},
  );

  /// Reads either form. Returns null when [text] is not an invite.
  static Invite? parse(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null) return null;
    if (uri.scheme == 'skitogether' && uri.host == 'join') {
      final server = parseServer(uri.queryParameters['server'] ?? '');
      final code = uri.queryParameters['code'];
      return server == null || code == null || code.isEmpty
          ? null
          : Invite(server: server, code: code);
    }
    if (uri.scheme != 'https' && uri.scheme != 'http') return null;
    final seg = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    if (uri.host.isEmpty || seg.length < 2 || seg[seg.length - 2] != 'j') return null;
    final base = seg.sublist(0, seg.length - 2).join('/');
    return Invite(
      server: Uri(
        scheme: uri.scheme,
        host: uri.host,
        port: uri.hasPort ? uri.port : null,
        path: base.isEmpty ? '' : '/$base',
      ),
      code: seg.last,
    );
  }
}

/// Turns what a person types ("ski.example.org") into a server address.
/// Uses https unless http:// is written out. Returns null when unusable.
Uri? parseServer(String text) {
  var t = text.trim();
  if (t.isEmpty) return null;
  if (!t.contains('://')) t = 'https://$t';
  final uri = Uri.tryParse(t);
  if (uri == null || uri.host.isEmpty) return null;
  if (uri.scheme != 'https' && uri.scheme != 'http') return null;
  final path = uri.path.replaceAll(RegExp(r'/+$'), '');
  return Uri(scheme: uri.scheme, host: uri.host, port: uri.hasPort ? uri.port : null, path: path);
}
