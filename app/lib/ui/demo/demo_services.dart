import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../../data/photo_picker.dart';
import '../clock.dart';
import '../format.dart';
import 'demo_map.dart';
import 'demo_offline_map.dart';
import 'demo_patrols.dart';
import 'demo_trip.dart';

// Lifts and pistes of See used by the demo.
const _medrigjoch = 'w51842448';
const _zeinis = 'w51842454';
const _familienglueck = 'w51844039';
const _versing = 'w302156628';
const _furglerblick = 'w1016649548';
const _piste15 = 'w1016649547';
const _piste20 = 'w1016649555';
const _piste22 = 'w254661897';
const _piste24 = 'w51844702';
const _piste30 = 'w51844511';
const _piste31 = 'w378888575';
const _piste32 = 'w1125721392';
const _piste40 = 'w1066914739';
const _valleyRun = ['w137171225', 'w137171224'];

const _morning = [
  DemoLeg.lift(_medrigjoch),
  DemoLeg.lift(_zeinis),
  DemoLeg.run([_piste15]),
  DemoLeg.lift(_familienglueck),
  DemoLeg.run([_piste22, _piste20]),
  DemoLeg.lift(_zeinis),
  DemoLeg.run([_piste15]),
  DemoLeg.lift(_familienglueck),
  DemoLeg.run([_piste24, _piste32, _piste30]),
  DemoLeg.lift(_versing),
  DemoLeg.run([_piste31]),
];

const _me = [
  ..._morning,
  DemoLeg.lift(_versing),
  DemoLeg.rest(6),
  DemoLeg.run([_piste31]),
  DemoLeg.lift(_versing),
  DemoLeg.run([_piste31]),
  DemoLeg.rest(41),
  DemoLeg.lift(_versing),
  DemoLeg.run([_piste31]), // 18: here the demo opens
  ..._afternoon,
];

const _afternoon = [
  DemoLeg.lift(_versing),
  DemoLeg.run([_piste31]),
  DemoLeg.lift(_versing),
  DemoLeg.rest(8),
  DemoLeg.run([_piste31]),
  DemoLeg.rest(20),
  DemoLeg.lift(_versing),
  DemoLeg.run([_piste31]),
];

/// The demo opens at five past one on the day it is used.
DateTime demoNow([DateTime? day]) {
  final d = day ?? DateTime.now();
  return DateTime(d.year, d.month, d.day, 13, 5, 20);
}

/// Everything invented for the demo mode and for screenshots.
class DemoWorld {
  DemoWorld({DateTime? now, this.running = true, bool inGroup = true, bool recording = true})
    : start = now ?? demoNow() {
    recorder = DemoRecorder(this, recording: recording);
    group = DemoGroup(this, inGroup: inGroup);
  }

  /// The moment the demo opens; [elapsed] seconds have passed since.
  final DateTime start;
  final bool running;
  int elapsed = 0;

  late final DemoRecorder recorder;
  late final DemoGroup group;
  late final DemoSessions sessions = DemoSessions(start);
  final settings = DemoSettings();
  final offlineMap = DemoOfflineMap();
  final skiTimes = DemoSkiTimes();

  /// None in the demo, whose pictures would have to be somebody's.
  PisteMapController pisteMaps = const NoPisteMaps();
  MapDataController mapData = DemoMapData();
  PatrolController patrols = DemoPatrols();
  Timer? _timer;

  DateTime get now => start.add(Duration(seconds: elapsed));

  late final services = AppServices(
    recorder: recorder,
    sessions: sessions,
    group: group,
    mapData: mapData,
    settings: settings,
    routes: DemoRoutes(),
    backup: DemoBackup(),
    offlineMap: offlineMap,
    skiTimes: skiTimes,
    pisteMaps: pisteMaps,
    patrols: patrols,
  );

  /// Sets the clock of all screens and lets everybody move.
  void open() {
    uiNow = () => now;
    if (running) _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  void tick([int seconds = 1]) {
    elapsed += seconds;
    recorder._publish();
    group._publish();
  }

  void close() {
    _timer?.cancel();
    uiNow = DateTime.now;
  }
}

class DemoRecorder implements RecorderController {
  DemoRecorder(this._world, {required bool recording}) {
    final raw = DemoTrip(_me, _world.start, seed: 4);
    _startIndex = raw.indexIn(18, 0.36);
    _trip = DemoTrip.aligned(raw, _startIndex, _world.start);
    _status = recording ? RecorderStatus.recording : RecorderStatus.idle;
    _publish();
  }

  final DemoWorld _world;
  late final DemoTrip _trip;
  late final int _startIndex;
  late RecorderStatus _status;

  /// Problems reported by [checkIssues] and [live]; tests set some.
  List<RecordingIssue> issues = [];
  bool saveFailed = false;
  bool _gpsOk = true;
  set gpsOk(bool ok) {
    _gpsOk = ok;
    _publish();
  }

  @override
  final ValueNotifier<LiveSnapshot> live = ValueNotifier(
    const LiveSnapshot(status: RecorderStatus.idle),
  );

  @override
  final ValueNotifier<bool?> runs = ValueNotifier(true);

  int get _index => math.min(_startIndex + _world.elapsed, _trip.points.length - 1);

  void _publish() {
    if (_status == RecorderStatus.idle) {
      live.value = const LiveSnapshot(status: RecorderStatus.idle);
      return;
    }
    if (_status == RecorderStatus.paused) return _pausePublish();
    final i = _index;
    final points = _trip.points;
    final segments = _trip.segmentsUntil(i);
    final current = segments.last;
    final lift = demoSkiMap.liftById[current.featureId];
    final fraction = lift == null ? null : projectOnLine(points[i].geo, lift.line)!.fraction;
    live.value = LiveSnapshot(
      status: _status,
      sessionId: 'demo-today',
      startedAt: points.first.time,
      last: points[i],
      stats: computeStats(points.sublist(0, i + 1), segments),
      activity: Activity(
        kind: ActivityKind.values.byName(current.kind.name),
        featureId: _currentPiste(current, points[i].geo)?.id ?? current.featureId,
        featureName: current.featureName,
        since: current.start,
      ),
      segments: segments,
      slopeDeg: current.kind == SegmentKind.run
          ? liveSlopeDeg(points.sublist(math.max(current.startIndex, i - 40), i + 1))
          : null,
      liftFraction: fraction,
      liftTopAt: fraction == null
          ? null
          : _world.now.add(Duration(seconds: ((1 - fraction) * demoRideSeconds(lift!)).round())),
      gpsOk: _gpsOk,
      saveFailed: saveFailed,
      pointCount: i + 1,
    );
  }

  void _pausePublish() {
    final v = live.value;
    live.value = LiveSnapshot(
      status: RecorderStatus.paused,
      sessionId: v.sessionId,
      startedAt: v.startedAt,
      last: v.last,
      stats: v.stats,
      segments: v.segments,
      gpsOk: v.gpsOk,
      pointCount: v.pointCount,
    );
  }

  @override
  Future<void> start() async {
    _status = RecorderStatus.recording;
    _publish();
  }

  @override
  Future<void> pause() async {
    _status = RecorderStatus.paused;
    _publish();
  }

  @override
  Future<void> stop() async {
    final day = live.value;
    if (day.status != RecorderStatus.idle) {
      _world.sessions.add(
        SessionDetail(
          summary: SessionSummary(
            id: day.sessionId!,
            name: 'See',
            areaName: 'See',
            start: day.startedAt!,
            end: _world.now,
            stats: day.stats,
          ),
          points: _trip.points.sublist(0, day.pointCount),
          segments: day.segments,
        ),
      );
    }
    _status = RecorderStatus.idle;
    _publish();
  }

  @override
  Future<List<RecordingIssue>> checkIssues() async => issues;

  @override
  Future<void> fixIssue(RecordingIssue issue) async => issues = [...issues]..remove(issue);

  @override
  Future<List<TrackPoint>> currentTrack() async =>
      _status == RecorderStatus.idle ? const [] : _trip.points.sublist(0, _index + 1);

  /// Where the phone is instead of on the demo's day; for tests.
  Stream<TrackPoint>? place;

  @override
  Stream<TrackPoint> locate() => place ?? Stream.value(_trip.points[_index]);
}

Piste? _currentPiste(Segment s, GeoPoint at) {
  Piste? best;
  var bestM = double.infinity;
  for (final id in s.featureIds) {
    final piste = demoSkiMap.pisteById[id];
    if (piste == null) continue;
    final d = projectOnLine(at, piste.line)!.distanceM;
    if (d < bestM) (best, bestM) = (piste, d);
  }
  return best;
}

/// A friend going round and round on the same legs.
class _Friend {
  _Friend(
    this.id,
    this.name,
    this.color,
    List<DemoLeg> legs,
    int leg,
    double fraction, {
    this.maxDifficulty = Difficulty.advanced,
    this.paused = false,
    this.lastSeen,
    this.lag = 0,
    this.battery = 70,
    int seed = 1,
    double pace = 1,
  }) : trip = DemoTrip(legs, DateTime.utc(2026), seed: seed, pace: pace) {
    startIndex = trip.indexIn(leg, fraction);
  }

  final String id;
  final String name;
  final int color;
  final Difficulty maxDifficulty;
  final bool paused;

  /// Set for a phone without reception: the position stays old.
  final Duration? lastSeen;

  /// Seconds their positions are late, as with poor reception.
  final int lag;
  final int battery;
  final DemoTrip trip;
  late final int startIndex;

  Member member(
    DateTime start,
    int elapsed, {
    Duration? cutOff,
    required bool admin,
    required bool follower,
    DateTime? awaySince,
    GroupMessage? message,
    HelpCall? help,
    GeoPoint? standsAt,
    bool possibleAccident = false,
  }) {
    final time = start.add(Duration(seconds: elapsed));
    final silent = cutOff == null ? lastSeen : cutOff + (lastSeen ?? Duration.zero);
    final seen = silent == null ? time.subtract(Duration(seconds: lag)) : start.subtract(silent);
    final i = (startIndex + (silent == null ? elapsed - lag : 0)) % trip.points.length;
    final p = trip.points[i];
    final segment = trip.segments.lastWhere(
      (s) => s.startIndex <= i,
      orElse: () => trip.segments.first,
    );
    final piste = _currentPiste(segment, p.geo);
    final featureId = piste?.id ?? segment.featureId;
    return Member(
      id: id,
      name: name,
      color: color,
      paused: paused && !follower,
      maxDifficulty: maxDifficulty,
      admin: admin,
      follower: follower,
      awaySince: awaySince,
      message: message,
      help: help,
      lastSeen: seen,
      position: paused || follower
          ? null
          : LivePosition(
              lat: standsAt?.lat ?? p.lat,
              lon: standsAt?.lon ?? p.lon,
              ele: p.ele,
              speed: standsAt == null ? p.speed : 0,
              accuracy: 6,
              battery: battery,
              time: seen,
              activity: standsAt == null
                  ? Activity(
                      kind: ActivityKind.values.byName(segment.kind.name),
                      featureId: featureId,
                      featureName: demoSkiMap.featureTitle(featureId),
                      since: seen.subtract(p.time.difference(segment.start)),
                    )
                  : Activity(kind: ActivityKind.rest, since: start),
              possibleAccident: possibleAccident,
            ),
    );
  }
}

class DemoGroup implements GroupController {
  DemoGroup(this._world, {required this._inGroup}) {
    _publish();
  }

  final DemoWorld _world;
  bool _inGroup;
  bool _mePaused = false;
  String? _lostGroup;
  bool _lostGroupOver = false;
  Duration? _cutOff;
  late DateTime _expiresAt = demoExpiry(_world.start);
  final Map<String, DateTime> _awaySince = {};
  final Set<String> _admins = {'me'};

  final Set<String> _followers = {};
  MeetPoint? _meet;
  SharedRoute? _route;
  String _groupName = 'See on Saturday';
  GroupLink link = GroupLink.online;

  /// The newest route, also one for others only.
  SharedRoute? lastShared;

  /// False with a server that gives every route to everybody.
  bool _routesForSome = true;
  set routesForSome(bool value) {
    _routesForSome = value;
    _publish();
  }

  /// False with a server that does not know messages and calls for help yet.
  bool _canMessage = true;
  set canMessage(bool value) {
    _canMessage = value;
    _publish();
  }

  late final List<_Friend> _friends = [
    _Friend(
      'lena',
      'Lena',
      0xD6249F,
      const [
        DemoLeg.lift(_versing),
        DemoLeg.run([_piste31]),
      ],
      0,
      0.56,
    ),
    _Friend(
      'jonas',
      'Jonas',
      0xF26B00,
      const [
        DemoLeg.lift(_versing),
        DemoLeg.run([_piste31]),
      ],
      1,
      0.62,
      lag: 25,
      pace: 0.9,
      seed: 3,
    ),
    _Friend(
      'nora',
      'Nora',
      0x008C95,
      const [
        DemoLeg.lift(_furglerblick),
        DemoLeg.run([_piste40]),
        DemoLeg.rest(45),
      ],
      2,
      0.28,
      maxDifficulty: Difficulty.intermediate,
      battery: 14,
    ),
    _Friend(
      'tobi',
      'Tobi',
      0x7C3AED,
      const [
        DemoLeg.lift(_familienglueck),
        DemoLeg.run([_piste24]),
      ],
      1,
      0.75,
      lastSeen: const Duration(minutes: 14),
    ),
    _Friend(
      'mia',
      'Mia',
      0x8D5524,
      const [
        DemoLeg.lift(_zeinis),
        DemoLeg.run([_piste15]),
      ],
      0,
      0.5,
      paused: true,
      maxDifficulty: Difficulty.easy,
    ),
  ];

  @override
  final ValueNotifier<GroupView> view = ValueNotifier(const GroupView());

  @override
  final ValueNotifier<Invite?> pendingInvite = ValueNotifier(null);

  @override
  final ValueNotifier<bool> showMeet = ValueNotifier(false);

  @override
  final ValueNotifier<bool> showHelp = ValueNotifier(false);

  @override
  final ValueNotifier<String?> showMember = ValueNotifier(null);

  @override
  final ValueNotifier<bool> watched = ValueNotifier(false);

  @override
  final ValueNotifier<MyHelp?> myHelp = ValueNotifier(null);

  /// My messages wait for this, as with poor reception.
  Future<void>? reception;

  /// What everybody said last; Jonas has just finished his break.
  late final Map<String, GroupMessage> _messages = {
    'jonas': GroupMessage(
      id: 'demo',
      kind: MessageKind.goingOn,
      at: _world.start.subtract(const Duration(minutes: 2)),
    ),
  };
  final Map<String, HelpCall> _helps = {};
  final Map<String, GeoPoint> _standing = {};
  final Set<String> _knocked = {};
  final Map<String, int> _silentSince = {};

  /// Lets a friend wait somewhere, instead of going round.
  void standAt(String id, GeoPoint at) {
    _standing[id] = at;
    _publish();
  }

  /// A friend's phone had a hard knock, and they lie where they are.
  void knock(String id) {
    _knocked.add(id);
    standAt(id, _placeOf(id)!);
  }

  GroupMessage? _message(String id) {
    final message = _messages[id];
    return message == null || message.isOver(_world.now) ? null : message;
  }

  /// A friend says something, with where they are for [MessageKind.comeToMe].
  void say(String id, MessageKind kind) {
    _messages[id] = GroupMessage(
      id: '$id ${_world.now}',
      kind: kind,
      at: _world.now,
      place: kind == MessageKind.comeToMe ? _placeOf(id) : null,
    );
    _publish();
  }

  /// A friend calls for help; [endHelpOf] takes it back.
  void needHelp(String id) {
    final place = _placeOf(id);
    _helps[id] = HelpCall(
      id: '$id ${_world.now}',
      at: _world.now,
      place: place,
      accuracy: place == null ? null : 6,
    );
    _publish();
  }

  void endHelpOf(String id) {
    _helps.remove(id);
    _publish();
  }

  GeoPoint? _placeOf(String id) =>
      view.value.group?.members.where((m) => m.id == id).firstOrNull?.position?.geo;

  @override
  Future<void> sendMessage(MessageKind kind, {GeoPoint? where}) async {
    await reception;
    _messages['me'] = GroupMessage(id: '${_world.now}', kind: kind, at: _world.now, place: where);
    _publish();
  }

  @override
  Future<void> clearMessage() async {
    _messages.remove('me');
    _publish();
  }

  @override
  Future<void> callForHelp(GeoPoint? where, {double? accuracy}) async {
    myHelp.value = MyHelp(
      at: myHelp.value?.at ?? _world.now,
      place: where ?? myHelp.value?.place,
      sentAt: _world.now,
    );
    _publish();
  }

  @override
  Future<void> endHelp() async {
    myHelp.value = null;
    _publish();
  }

  /// My call as it is after the group ended or I was removed.
  void loseHelp() {
    final help = myHelp.value;
    if (help == null) return;
    myHelp.value = MyHelp(at: help.at, place: help.place, sentAt: help.sentAt, lost: true);
  }

  void _publish() {
    if (!_inGroup) {
      view.value = GroupView(lostGroup: _lostGroup, lostGroupOver: _lostGroupOver);
      return;
    }
    final live = _world.recorder.live.value;
    final me = _world.settings.settings.value;
    final last = live.last;
    view.value = GroupView(
      link: link,
      myId: 'me',
      server: Uri.parse('https://ski.example.org'),
      updatedAt: _world.now.subtract(_cutOff ?? Duration.zero),
      group: GroupState(
        id: 'demo',
        name: _groupName,
        inviteCode: 'K7MQ2XHD',
        expiresAt: _expiresAt,
        meet: _meet,
        route: _route,
        canMessage: _canMessage,
        routesForSome: _routesForSome,
        members: [
          Member(
            id: 'me',
            name: me.name,
            color: me.color,
            paused: _mePaused,
            maxDifficulty: me.maxDifficulty,
            admin: _admins.contains('me'),
            awaySince: _awaySince['me'],
            message: _message('me'),
            help: switch (myHelp.value) {
              final h? => HelpCall(id: 'mine', at: h.at, place: h.place),
              _ => null,
            },
            lastSeen: _world.now,
            position: last == null || _mePaused
                ? null
                : LivePosition(
                    lat: last.lat,
                    lon: last.lon,
                    ele: last.ele,
                    speed: last.speed,
                    time: last.time,
                    battery: 82,
                    activity: live.activity,
                  ),
          ),
          for (final f in _friends)
            f.member(
              _world.start,
              _silentSince[f.id] ?? _world.elapsed,
              cutOff: _cutOff,
              admin: _admins.contains(f.id),
              follower: _followers.contains(f.id),
              awaySince: _awaySince[f.id],
              message: _message(f.id),
              help: _helps[f.id],
              standsAt: _standing[f.id],
              possibleAccident: _knocked.contains(f.id),
            ),
        ],
      ),
    );
  }

  /// A friend's phone has no reception from now on.
  void silence(String id) {
    _silentSince[id] = _world.elapsed;
    _publish();
  }

  /// Lets a friend only watch in the browser.
  void setFollower(String id) {
    _followers.add(id);
    _publish();
  }

  /// No reception on this phone: nothing new since then.
  void cutOff(Duration ago) {
    link = GroupLink.offline;
    _cutOff = ago;
    _publish();
  }

  /// The group reached its end, or an admin removed me.
  void loseGroup({required bool over}) {
    _lostGroupOver = over;
    _setInGroup(false, lost: _groupName);
  }

  static const longName = 'Maximilian von Hohenfels-Berg';

  /// Twelve people, some with names that do not fit.
  void fillUp() {
    const names = [longName, 'Anna-Katharina Obermoser', 'Bartholomäus', 'Jo', 'Ida', 'Emil'];
    for (final (i, name) in names.indexed) {
      _friends.add(
        _Friend(
          'more-$i',
          name,
          const [0x1E88E5, 0xF2B705, 0x5B7A00, 0xD6249F, 0xF26B00, 0x008C95][i],
          i.isEven
              ? const [
                  DemoLeg.lift(_versing),
                  DemoLeg.run([_piste31]),
                ]
              : const [
                  DemoLeg.run([_piste40]),
                  DemoLeg.lift(_furglerblick),
                ],
          0,
          0.15 + 0.12 * i,
          seed: 10 + i,
          battery: i == 0 ? 9 : 60,
        ),
      );
    }
    _publish();
  }

  @override
  Future<ServerInfo> serverInfo(Uri server) async =>
      ServerInfo(name: 'Demo server', createCodeRequired: server.host.startsWith('code'));

  @override
  Future<InvitePreview> preview(Invite invite) async => InvitePreview(
    groupName: 'See on Saturday',
    memberCount: 5,
    expiresAt: demoExpiry(_world.start),
  );

  @override
  Future<void> create({
    required Uri server,
    required String groupName,
    required DateTime expiresAt,
    String? createCode,
  }) async {
    _groupName = groupName;
    _expiresAt = expiresAt;
    _setInGroup(true);
  }

  @override
  Future<void> join(Invite invite) async => _setInGroup(true);

  @override
  Future<void> leave() async => _setInGroup(false);

  void _setInGroup(bool value, {String? lost}) {
    _inGroup = value;
    _lostGroup = lost;
    _meet = null;
    _route = null;
    _awaySince.clear();
    _messages.remove('me');
    _helps.clear();
    myHelp.value = null;
    _publish();
  }

  @override
  Future<void> setSharingPaused(bool paused) async {
    _mePaused = paused;
    _publish();
  }

  @override
  Future<void> setAway(bool away) => setMemberAway('me', away);

  @override
  Future<void> setMemberAway(String memberId, bool away) async {
    away ? _awaySince.putIfAbsent(memberId, () => _world.now) : _awaySince.remove(memberId);
    _publish();
  }

  @override
  Future<void> setMeet(GeoPoint where, String label, {DateTime? at}) async {
    _meet = MeetPoint(
      lat: where.lat,
      lon: where.lon,
      label: label,
      byMemberId: 'me',
      setAt: _world.now,
      at: at,
    );
    _publish();
  }

  @override
  Future<void> clearMeet() async {
    _meet = null;
    _publish();
  }

  @override
  Future<void> updateGroup({String? name, DateTime? expiresAt}) async {
    _groupName = name ?? _groupName;
    _expiresAt = expiresAt ?? _expiresAt;
    _publish();
  }

  @override
  Future<void> endGroup() async => _setInGroup(false, lost: _groupName);

  @override
  Future<void> setAdmin(String memberId, bool admin) async {
    admin ? _admins.add(memberId) : _admins.remove(memberId);
    _publish();
  }

  @override
  Future<void> removeMember(String memberId) async {
    _friends.removeWhere((f) => f.id == memberId);
    _publish();
  }

  @override
  Future<void> setRoute(
    String name,
    List<RouteStop> stops, {
    DateTime? startAt,
    Set<String>? people,
  }) async {
    final route = lastShared = SharedRoute(
      name: name,
      stops: stops,
      byMemberId: 'me',
      setAt: _world.now,
      startAt: startAt,
      people: people,
    );
    if (route.isFor('me')) _route = route;
    _publish();
  }

  @override
  Future<void> clearRoute() async {
    _route = null;
    _publish();
  }

  @override
  Invite? get invite =>
      _inGroup ? Invite(server: Uri.parse('https://ski.example.org'), code: 'K7MQ2XHD') : null;
}

DateTime demoExpiry(DateTime now) => DateTime(now.year, now.month, now.day + 1, 4);

class DemoSettings implements SettingsStore {
  @override
  final ValueNotifier<AppSettings> settings = ValueNotifier(
    const AppSettings(name: 'Alex', color: 0x1E88E5, pisteAsked: true, onboardingDone: true),
  );

  @override
  Future<void> update(AppSettings value) async => settings.value = value;
}

class DemoSkiTimes implements SkiTimesController {
  /// Reported by [missing]; tests set some.
  List<RecordingIssue> issues = [];

  @override
  final ValueNotifier<SkiTimes?> times = ValueNotifier(null);
  @override
  final ValueNotifier<bool> showDay = ValueNotifier(false);
  @override
  SkiTimes get suggestion => SkiTimes(lastDay: uiNow().add(const Duration(days: 6)));
  @override
  Future<void> save(SkiTimes? times) async => this.times.value = times;
  @override
  final ValueNotifier<DateTime?> skipped = ValueNotifier(null);
  @override
  Future<void> skipToday(bool skip) async => skipped.value = skip ? uiNow() : null;
  @override
  Future<List<RecordingIssue>> missing() async => issues;
}

class DemoRoutes implements RouteStore {
  @override
  final ValueNotifier<RouteBook> book = ValueNotifier(const RouteBook());

  @override
  Future<void> update(RouteBook value) async => book.value = value;
}

class DemoBackup implements Backup {
  @override
  final ValueNotifier<DateTime?> lastSaved = ValueNotifier(null);

  @override
  Future<bool> save() async {
    lastSaved.value = uiNow();
    return true;
  }

  @override
  Future<bool> saveGpx() async => true;
}

class DemoSessions implements SessionStore {
  DemoSessions(DateTime now) {
    const short = [..._morning, DemoLeg.rest(38), ..._afternoon];
    const long = [..._morning, DemoLeg.rest(45), ..._afternoon, DemoLeg.rest(3), ..._afternoon];
    const valley = [
      DemoLeg.lift(_medrigjoch),
      DemoLeg.run(_valleyRun),
      DemoLeg.lift(_medrigjoch),
      DemoLeg.run(_valleyRun),
      ..._morning,
    ];
    final plan = [
      (1, 'See', long, 1.06),
      (2, 'Fresh snow', short, 0.94),
      (3, 'See', long, 1.0),
      (17, 'See', valley, 0.9),
      (18, 'With Lena and Tobi', short, 1.02),
      (300, 'See', long, 0.92),
      (301, 'See', short, 0.88),
      (328, 'First day of the holiday', valley, 0.85),
    ];
    for (final (i, (daysAgo, name, legs, pace)) in plan.indexed) {
      final start = DateTime(now.year, now.month, now.day - daysAgo, 9, 4 + 7 * (i % 4));
      final trip = DemoTrip(legs, start, seed: 20 + i, pace: pace, stepS: 2);
      final summary = SessionSummary(
        id: 'demo-$i',
        name: name,
        areaName: 'See',
        start: trip.points.first.time,
        end: trip.points.last.time,
        stats: computeStats(trip.points, trip.segments),
        imported: daysAgo > 100,
      );
      _details[summary.id] = SessionDetail(
        summary: summary,
        points: trip.points,
        segments: trip.segments,
      );
    }
    _publish();
  }

  final Map<String, SessionDetail> _details = {};

  @override
  double get pace => 1;

  @override
  final ValueNotifier<List<SessionSummary>> sessions = ValueNotifier(const []);

  @override
  final ValueNotifier<List<DeletedDay>> deleted = ValueNotifier(const []);

  /// What [deleted] shows, with all there is of each day.
  final _bin = <String, SessionDetail>{};

  void _publish() =>
      sessions.value = [for (final d in _details.values) d.summary]
        ..sort((a, b) => b.start.compareTo(a.start));

  void add(SessionDetail day) {
    _details[day.summary.id] = day;
    _publish();
  }

  @override
  Future<SessionDetail?> load(String id) => SynchronousFuture(_details[id]);

  final _measured = <String, List<Segment>>{};

  @override
  Future<Map<String, List<Segment>>> segmentsOf(List<String> ids) => SynchronousFuture({
    for (final id in ids)
      if (_details[id] case final day?)
        id: _measured[id] ??= [
          for (final s in day.segments)
            s.kind == SegmentKind.run
                ? s.copyWith(pistes: pisteRides(day.points, s, demoSkiMap))
                : s,
        ],
  });

  @override
  Future<void> rename(String id, String name) async =>
      _describe(id, (day) => day.copyWith(name: name));

  void _describe(String id, SessionSummary Function(SessionSummary) change) {
    final old = _details[id];
    if (old == null) return;
    _details[id] = SessionDetail(
      points: old.points,
      segments: old.segments,
      summary: change(old.summary),
    );
    _publish();
  }

  @override
  Future<void> setNote(String id, String note) async =>
      _describe(id, (day) => day.copyWith(note: note));

  /// Chosen photos, only kept as long as the demo runs.
  final _photos = <Uint8List>[];

  /// How photos are chosen.
  Future<List<Uint8List>> Function() pick = pickPhotos;

  @override
  Future<void> addPhotos(String id) async {
    final first = _photos.length;
    _photos.addAll(await pick());
    _describe(
      id,
      (day) =>
          day.copyWith(photos: [...day.photos, for (var i = first; i < _photos.length; i++) i]),
    );
  }

  @override
  Future<Uint8List?> photo(int photo) => SynchronousFuture(_photos[photo]);

  @override
  Future<Undo?> deletePhoto(int photo) async {
    final day = _details.values.where((d) => d.summary.photos.contains(photo)).firstOrNull;
    if (day == null) return null;
    final SessionSummary(:id, photos: before) = day.summary;
    _describe(id, (day) => day.copyWith(photos: [...before]..remove(photo)));
    return () async => _describe(id, (day) => day.copyWith(photos: before));
  }

  @override
  Future<Undo?> delete(String id) async {
    final day = _bin[id] = _details.remove(id)!;
    deleted.value = [(day: day.summary, at: uiNow()), ...deleted.value];
    _publish();
    return () => bringBack(id);
  }

  @override
  Future<void> bringBack(String id) async {
    if (_bin[id] case final day?) _details[id] = day;
    await deleteForGood(id);
    _publish();
  }

  @override
  Future<void> deleteForGood(String id) async {
    _bin.remove(id);
    deleted.value = [
      for (final d in deleted.value)
        if (d.day.id != id) d,
    ];
  }

  @override
  Future<Undo?> cut(String id, DateTime from, DateTime to) async {
    final day = _details[id]!;
    final all = await wholeTrack(id);
    final undo = await _change(
      [id],
      [
        _part(day, [
          for (final p in all)
            if (!p.time.isBefore(from) && !p.time.isAfter(to)) p,
        ], id: id),
      ],
    );
    _whole[id] = all;
    return undo;
  }

  @override
  Future<Undo?> split(String id, DateTime at) {
    final day = _details[id]!;
    final i = day.points.indexWhere((p) => !p.time.isBefore(at));
    return _change(
      [id],
      [
        _part(day, day.points.sublist(0, i), id: '$id-a'),
        _part(day, day.points.sublist(i), id: '$id-b'),
      ],
    );
  }

  @override
  Future<Undo?> join(String id, String other) {
    final days = [_details[id]!, _details[other]!]
      ..sort((a, b) => a.summary.start.compareTo(b.summary.start));
    return _change(
      [id, other],
      [
        _part(days.first, [for (final d in days) ...d.points], id: '$id-$other'),
      ],
    );
  }

  @override
  Future<List<TrackPoint>> wholeTrack(String id) =>
      SynchronousFuture(_whole[id] ?? _details[id]!.points);

  final Map<String, List<TrackPoint>> _whole = {};

  Future<Undo?> _change(List<String> away, List<SessionDetail> instead) async {
    final before = {..._details};
    away.forEach(_details.remove);
    for (final d in instead) {
      _details[d.summary.id] = d;
    }
    _publish();
    return () async {
      _details
        ..clear()
        ..addAll(before);
      _publish();
    };
  }

  static SessionDetail _part(SessionDetail day, List<TrackPoint> points, {required String id}) {
    final segments = segmentTrack(points, map: demoSkiMap);
    return SessionDetail(
      points: points,
      segments: segments,
      summary: SessionSummary(
        id: id,
        name: day.summary.name,
        areaName: day.summary.areaName,
        start: points.first.time,
        end: points.last.time,
        stats: computeStats(points, segments),
        imported: day.summary.imported,
        note: day.summary.note,
        photos: day.summary.photos,
      ),
    );
  }

  void clear() {
    _details.clear();
    _publish();
  }

  @override
  Future<GpxImport?> importGpx() async => nextImport;

  /// What choosing files leads to; there are none in the demo.
  GpxImport? nextImport;

  @override
  Future<void> shareGpx(String id) async {}
}
