/// The contract between the screens (`lib/ui`) and everything underneath
/// (`lib/data`, `lib/recording`, `lib/group`, `lib/map`).
///
/// Screens only use these types. Real implementations are wired up in
/// `main.dart`; tests and the demo mode use fakes.
library;

import 'dart:ui' as ui;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

// ---------------------------------------------------------------- recording

enum RecorderStatus { idle, recording, paused }

/// What the recorder publishes about once a second while recording.
class LiveSnapshot {
  const LiveSnapshot({
    required this.status,
    this.sessionId,
    this.startedAt,
    this.last,
    this.stats = const TrackStats(),
    this.activity = const Activity(kind: ActivityKind.unknown),
    this.segments = const [],
    this.slopeDeg,
    this.liftFraction,
    this.liftTopAt,
    this.gpsOk = false,
    this.saveFailed = false,
    this.pointCount = 0,
  });

  final RecorderStatus status;
  final String? sessionId;
  final DateTime? startedAt;

  /// Newest fix.
  final TrackPoint? last;
  final TrackStats stats;
  final Activity activity;

  /// Finished segments plus the current one, oldest first.
  final List<Segment> segments;

  /// Steepness of the last few dozen metres, degrees, positive downhill.
  /// Null when standing still, on a lift or unknown.
  final double? slopeDeg;

  /// 0..1 along the lift being ridden, and the expected arrival at its top.
  final double? liftFraction;
  final DateTime? liftTopAt;

  /// A usable fix arrived in the last 15 seconds.
  final bool gpsOk;

  /// The newest fixes could not be written, most likely because the storage is
  /// full. They are kept in memory and tried again every few seconds.
  final bool saveFailed;
  final int pointCount;

  /// The same with short breaks counted as skiing, see [AppSettings.joinShortBreaks].
  LiveSnapshot get withoutShortBreaks => LiveSnapshot(
    status: status,
    sessionId: sessionId,
    startedAt: startedAt,
    last: last,
    stats: stats.withoutShortBreaks,
    activity: activity,
    segments: joinShortBreaks(segments),
    slopeDeg: slopeDeg,
    liftFraction: liftFraction,
    liftTopAt: liftTopAt,
    gpsOk: gpsOk,
    saveFailed: saveFailed,
    pointCount: pointCount,
  );
}

/// Something that would make recording unreliable, shown with a "fix" button.
enum RecordingIssue {
  locationPermission,
  preciseLocation,
  locationServiceOff,
  notificationPermission,
  batteryOptimization,

  /// Location is allowed only "while using the app". Recording works, but
  /// Android will not let it continue by itself if the system ever kills it.
  backgroundLocation,

  /// It is switched on, and on this phone it stops the GPS together with the screen.
  batterySaver,
}

abstract class RecorderController {
  ValueListenable<LiveSnapshot> get live;

  /// Whether the background service runs: for a recording or, without one, for my
  /// call for help, which then goes out and stays up to date with the app closed.
  /// Null while it is being started for a call.
  ValueListenable<bool?> get runs;

  /// Starts a session, or resumes the paused one. Throws [RecorderException]
  /// when location is not allowed.
  Future<void> start();
  Future<void> pause();

  /// Ends the session. It then shows up in history.
  Future<void> stop();

  Future<List<RecordingIssue>> checkIssues();

  /// Opens the matching permission dialog or settings page.
  Future<void> fixIssue(RecordingIssue issue);

  /// Points of the running session so far, for drawing the track.
  Future<List<TrackPoint>> currentTrack();

  /// Where I am, for as long as somebody listens: the newest place the phone knows
  /// first, which may be old or missing, then better ones. Works without a
  /// recording too. Ends at once without permission, and never throws.
  Stream<TrackPoint> locate();
}

class RecorderException implements Exception {
  const RecorderException(this.issue);
  final RecordingIssue issue;
}

/// The daily times in which recording starts and ends by itself.
class SkiTimes {
  const SkiTimes({
    this.from = 9 * 60,
    this.to = 16 * 60,
    this.days = everyDay,
    required this.lastDay,
  });

  static const everyDay = {1, 2, 3, 4, 5, 6, 7};

  /// Minutes after midnight, in local time; [from] is before [to].
  final int from;
  final int to;

  /// Weekdays like [DateTime.weekday], never empty.
  final Set<int> days;

  /// The last day on which it still starts.
  final DateTime lastDay;
}

abstract class SkiTimesController {
  /// Null while switched off, and once the last day is over.
  ValueListenable<SkiTimes?> get times;

  /// To begin with: the times used last, until the end of the group or for a week.
  SkiTimes get suggestion;

  /// Null switches it off. Within the times recording starts right away, unless
  /// it was already stopped by hand today.
  Future<void> save(SkiTimes? times);

  /// The day on which it does not start (any more): skipped, or stopped by hand.
  /// Local date, may be in the past.
  ValueListenable<DateTime?> get skipped;

  /// False takes it back; within the times recording then starts right away.
  Future<void> skipToday(bool skip);

  /// What keeps recording from starting by itself, to be fixed with
  /// [RecorderController.fixIssue]. Until then a notification asks for a tap.
  Future<List<RecordingIssue>> missing();

  /// The notification about a recording that started by itself was tapped. Whoever
  /// shows the day then sets it back to false.
  ValueNotifier<bool> get showDay;
}

// ------------------------------------------------------------------ history

/// One saved session without its points.
class SessionSummary {
  const SessionSummary({
    required this.id,
    required this.name,
    required this.start,
    required this.end,
    required this.stats,
    this.areaName,
    this.imported = false,
    this.note = '',
    this.photos = const [],
  });

  final String id;
  final String name;
  final DateTime start;
  final DateTime end;
  final TrackStats stats;
  final String? areaName;
  final bool imported;
  final String note;

  /// For [SessionStore.photo], in the order they were added.
  final List<int> photos;

  SessionSummary copyWith({String? name, String? note, List<int>? photos}) => SessionSummary(
    id: id,
    name: name ?? this.name,
    start: start,
    end: end,
    stats: stats,
    areaName: areaName,
    imported: imported,
    note: note ?? this.note,
    photos: photos ?? this.photos,
  );
}

/// A session with everything the detail screen needs.
class SessionDetail {
  const SessionDetail({
    required this.summary,
    required this.points,
    required this.segments,
    this.heights = Heights.none,
  });

  final SessionSummary summary;
  final List<TrackPoint> points;
  final List<Segment> segments;

  /// Of the ground where the day was, as far as the phone has them.
  final Heights heights;
}

class ImportResult {
  const ImportResult({
    this.imported = 0,
    this.extended = 0,
    this.duplicates = 0,
    this.failed = const [],
    this.tooNew = false,
  });

  /// Days that are new.
  final int imported;

  /// Days of which more is there than before.
  final int extended;

  /// Recordings that brought nothing new.
  final int duplicates;

  /// Names of files that could not be read.
  final List<String> failed;

  /// Among the files was a backup from a newer version of the app.
  final bool tooNew;
}

typedef ImportProgress = ({int done, int total});

/// Files the person has chosen, being read.
class GpxImport {
  const GpxImport({required this.progress, required this.result, required this.undo});

  /// Files read so far, null until it is known how many there are.
  final ValueListenable<ImportProgress?> progress;
  final Future<ImportResult> result;

  /// Takes everything back that this import changed.
  final Future<void> Function() undo;
}

/// Takes back the last change of a day.
typedef Undo = Future<void> Function();

/// A day in the bin, and since when.
typedef DeletedDay = ({SessionSummary day, DateTime at});

/// So long a deleted day can be brought back.
const keepDeleted = Duration(days: 30);

abstract class SessionStore {
  /// All saved sessions, newest first. Changes after import, stop, delete.
  ValueListenable<List<SessionSummary>> get sessions;

  /// The days in the bin, the last deleted one first.
  ValueListenable<List<DeletedDay>> get deleted;

  /// How fast this person skis, for [SkierProfile.speedFactor]. Learned from the
  /// last sessions, 1 as long as there are too few.
  double get pace;
  Future<SessionDetail?> load(String id);

  /// The runs, lifts and breaks of sessions by their ids, without their points.
  Future<Map<String, List<Segment>>> segmentsOf(List<String> ids);
  Future<void> rename(String id, String name);

  /// These change a day by hand, and return what undoes that, or null when it was not possible.
  /// The numbers are computed anew before they end.
  ///
  /// A deleted day lies in the bin for [keepDeleted].
  Future<Undo?> delete(String id);

  /// Shows only the part [from]..[to] of all that was recorded. The rest stays on the phone.
  Future<Undo?> cut(String id, DateTime from, DateTime to);

  /// Makes two days of one, the second from [at] on.
  Future<Undo?> split(String id, DateTime at);

  /// Makes one day of two.
  Future<Undo?> join(String id, String other);

  /// Takes a day out of the bin again.
  Future<void> bringBack(String id);

  /// Deletes a day in the bin. Nothing undoes that.
  Future<void> deleteForGood(String id);

  /// Empty takes the note away.
  Future<void> setNote(String id, String note);

  /// Lets the person choose photos, and keeps copies of them at this day.
  Future<void> addPhotos(String id);
  Future<Uint8List?> photo(int photo);
  Future<Undo?> deletePhoto(int photo);

  /// All that was recorded, also what was cut off.
  Future<List<TrackPoint>> wholeTrack(String id);

  /// Lets the person choose GPX files (also zip archives of them) and starts to import them.
  /// Null when cancelled.
  Future<GpxImport?> importGpx();

  /// Opens the share sheet with a GPX file of the session.
  Future<void> shareGpx(String id);
}

// ------------------------------------------------------------------- groups

enum GroupLink { none, connecting, online, offline }

class GroupView {
  const GroupView({
    this.link = GroupLink.none,
    this.group,
    this.myId,
    this.server,
    this.updatedAt,
    this.lostGroup,
    this.lostGroupOver = false,
  });

  /// [GroupLink.none] means: not in a group.
  final GroupLink link;
  final GroupState? group;
  final String? myId;
  final Uri? server;

  /// When the last state arrived; older data is still shown while offline.
  final DateTime? updatedAt;

  /// Name of the group this person was in until an admin removed them or ended it:
  /// "You are no longer in this group". Null again after joining or creating one.
  final String? lostGroup;

  /// Whether [lostGroup] had simply reached its end.
  final bool lostGroupOver;

  bool get inGroup => group != null;

  Member? get me {
    for (final m in group?.members ?? const <Member>[]) {
      if (m.id == myId) return m;
    }
    return null;
  }

  Iterable<Member> get others => (group?.members ?? const <Member>[]).where((m) => m.id != myId);
}

class ServerInfo {
  const ServerInfo({required this.name, required this.createCodeRequired});
  final String name;
  final bool createCodeRequired;
}

class InvitePreview {
  const InvitePreview({
    required this.groupName,
    required this.memberCount,
    required this.expiresAt,
  });
  final String groupName;
  final int memberCount;
  final DateTime expiresAt;
}

/// [code] is one of the codes in docs/PROTOCOL.md, or `offline`, `not_a_server`
/// or `incompatible`.
class GroupException implements Exception {
  const GroupException(this.code, [this.message]);
  final String code;
  final String? message;
}

/// My own call for help. It reaches the group only, never the rescue service.
class MyHelp {
  const MyHelp({required this.at, this.place, this.sentAt, this.ended = false, this.lost = false});

  /// When I called.
  final DateTime at;

  /// Null when the phone did not know where it was.
  final GeoPoint? place;

  /// When it reached the server; null while there was no reception yet.
  final DateTime? sentAt;

  /// Taken back, but the group has not heard that yet.
  final bool ended;

  /// Friends no longer see it, because the group ended or I was removed. Stays
  /// until [GroupController.endHelp] or a new group; there is nobody to send it to.
  final bool lost;
}

abstract class GroupController {
  ValueListenable<GroupView> get view;

  /// Invites opened from outside (link or QR scanned by the camera app).
  /// Set back to null once handled.
  ValueNotifier<Invite?> get pendingInvite;

  /// The notification about the meeting point was tapped. Set back to false once
  /// it is on screen; by then the group may no longer have one.
  ValueNotifier<bool> get showMeet;

  Future<ServerInfo> serverInfo(Uri server);
  Future<InvitePreview> preview(Invite invite);
  Future<void> create({
    required Uri server,
    required String groupName,
    required DateTime expiresAt,
    String? createCode,
  });
  Future<void> join(Invite invite);
  Future<void> leave();

  /// Hides my position from the group without stopping the recording.
  Future<void> setSharingPaused(bool paused);

  /// Sits out for a while, or is back. My position is still shared.
  Future<void> setAway(bool away);
  Future<void> setMeet(GeoPoint where, String label, {DateTime? at});
  Future<void> clearMeet();

  // Only with [GroupState.canMessage].

  /// Tells the whole group something with one tap. Too many in a short time end
  /// in a [GroupException] `too_many_requests`.
  Future<void> sendMessage(MessageKind kind, {GeoPoint? where});

  /// Takes my message back.
  Future<void> clearMessage();

  /// Null while I have not called for help. Recording does not end by itself while
  /// a call is out that is not [MyHelp.lost].
  ValueListenable<MyHelp?> get myHelp;

  /// Calls the group for help. Never throws: without reception it is sent again
  /// and again, also with the app closed if [RecorderController.runs]. Once more while a
  /// call is out corrects its place.
  Future<void> callForHelp(GeoPoint? where, {double? accuracy});

  /// I am fine again. Never throws either.
  Future<void> endHelp();

  /// The notification about my own call for help was tapped. The screens set it back
  /// to false; by then the call may be over.
  ValueNotifier<bool> get showHelp;

  /// The notification about somebody was tapped: their id. Set back to null once
  /// they are on screen; by then they may have left.
  ValueNotifier<String?> get showMember;

  /// To be set by the screens: whether the map with the friends is what one sees.
  /// Then there are no notifications but for calls for help.
  ValueNotifier<bool> get watched;

  // For admins only; others get a [GroupException] `not_admin`.
  Future<void> updateGroup({String? name, DateTime? expiresAt});

  /// Ends the group for everyone.
  Future<void> endGroup();
  Future<void> setAdmin(String memberId, bool admin);
  Future<void> setMemberAway(String memberId, bool away);

  /// Also makes a new invite code, so that the old invite does not let them back in.
  Future<void> removeMember(String memberId);

  /// Shares a route of up to [maxRouteStops] stops, in place of the one before.
  /// Without [startAt] the group sets off right away.
  ///
  /// With [people], their ids, only they get it, and the others keep theirs. That needs
  /// [GroupState.routesForSome]: without it this ends in a [GroupException] `incompatible`.
  Future<void> setRoute(
    String name,
    List<RouteStop> stops, {
    DateTime? startAt,
    Set<String>? people,
  });

  /// Ends the route I see, for all who have it.
  Future<void> clearRoute();

  /// The invite as of now. It changes when somebody is removed, so do not keep it.
  Invite? get invite;
}

// ----------------------------------------------------------------- map data

enum MapDataStatus { none, loading, ready, offline }

class MapDataView {
  const MapDataView({required this.status, required this.map});
  final MapDataStatus status;
  final SkiMap map;
}

/// Ride time of a lift as well as we know it.
class LiftEstimate {
  const LiftEstimate({required this.seconds, required this.source, this.samples = 0});
  final int seconds;
  final LiftEstimateSource source;
  final int samples;
}

enum LiftEstimateSource { mine, group, mapData, guess }

abstract class MapDataController {
  ValueListenable<MapDataView> get view;

  /// Loads the lifts and pistes around [center] from the cache, then refreshes
  /// them from the network when they are old. Calls for the same place are cheap.
  Future<void> ensureAround(GeoPoint center);

  /// Ski areas by name, for looking at a place one is not at.
  Future<List<SkiArea>> searchAreas(String query);

  LiftEstimate liftEstimate(Lift lift);
}

// -------------------------------------------------------------- offline map

/// A ski area whose background map can be kept on the phone.
class OfflineArea {
  const OfflineArea({
    required this.id,
    required this.name,
    required this.megabytes,
    required this.southWest,
    required this.northEast,
  });

  final String id;
  final String name;

  /// An estimate until the map is on the phone, then its real size.
  final int megabytes;
  final GeoPoint southWest;
  final GeoPoint northEast;
}

class OfflineMapView {
  const OfflineMapView({
    this.here,
    this.offer = false,
    this.loading,
    this.progress = 0,
    this.failed,
    this.storageFull = false,
    this.kept,
    this.keptAt,
    this.tiles,
  });

  /// The ski area this phone or its group is at, or else the one looked at.
  final OfflineArea? here;

  /// Ask now whether to keep the map of [here]. Stays until answered.
  final bool offer;

  /// Being downloaded, and how much of it is there, 0..1.
  final OfflineArea? loading;
  final double progress;

  /// The last download did not finish. The map kept before is still there.
  final OfflineArea? failed;

  /// Why it failed: there was no room left for it.
  final bool storageFull;

  final OfflineArea? kept;
  final DateTime? keptAt;

  /// Address of the kept tiles, for the map style. It works for every other
  /// place too, as long as there is a connection.
  final String? tiles;
}

/// The background map (roads, names, woods, no hill shading) of one ski area,
/// kept for places without reception. The terms of the tile server allow this
/// only when a person asks for it, so nothing in here starts by itself.
abstract class OfflineMapController {
  ValueListenable<OfflineMapView> get view;

  /// The phone's own position became known without a recording.
  void located(GeoPoint at);

  /// Downloads the map, in place of the one kept before. Also refreshes it.
  /// Ends in [OfflineMapView.kept] or [OfflineMapView.failed], never throws.
  Future<void> keep(OfflineArea area);

  /// "Not now": nothing is offered again, but settings still have it.
  void dismissOffer();

  /// Cancels a running download, or else removes the kept map.
  Future<void> remove();
}

/// For the demo and for platforms without offline maps.
class NoOfflineMap implements OfflineMapController {
  const NoOfflineMap();

  @override
  ValueListenable<OfflineMapView> get view => const AlwaysStoppedAnimation(OfflineMapView());
  @override
  void located(GeoPoint at) {}
  @override
  Future<void> keep(OfflineArea area) async {}
  @override
  void dismissOffer() {}
  @override
  Future<void> remove() async {}
}

// -------------------------------------------------------------- piste maps

/// Why a resort's piste map could not be loaded.
enum PisteMapProblem {
  offline,

  /// The resort's website no longer has it at the known address.
  moved,
  storageFull,
  unreadable,
}

/// A resort's piste map on this phone, cut into tiles of several sizes. Level 0 is the
/// sharpest, each further one half as large.
class PisteMapPicture {
  const PisteMapPicture({
    required this.width,
    required this.height,
    required this.levels,
    required this.tile,
    this.panorama,
  });

  static const tilePx = 512;

  /// Pixels of level 0.
  final int width;
  final int height;
  final int levels;
  final Future<ui.Image> Function(int level, int x, int y) tile;

  /// Where places are on exactly this picture. Null for one nobody has prepared yet: then
  /// nothing may be shown on it.
  final Panorama? panorama;

  double get ratio => height / width;
}

class PisteMapView {
  const PisteMapView({
    this.here,
    this.progress,
    this.preparing = false,
    this.problem,
    this.picture,
    this.newer = false,
  });

  /// The area looked at, if there is a piste map for it. It has a source.
  final Panorama? here;

  /// 0..1 while the map of [here] is being loaded or, when [preparing], cut into tiles.
  final double? progress;
  final bool preparing;

  /// Why the last try failed.
  final PisteMapProblem? problem;

  /// The map of [here], once it is on the phone.
  final PisteMapPicture? picture;

  /// The resort has a newer one than [picture].
  final bool newer;
}

/// The painted piste maps of ski areas. The pictures belong to the resorts: a phone loads one
/// from the resort's own website, only when a person asks for it, and gives it to nobody.
abstract class PisteMapController {
  ValueListenable<PisteMapView> get view;

  /// The map looks at this place now.
  void lookAt(GeoPoint center);

  /// Loads the piste map of [PisteMapView.here], or a newer one in place of it. Goes on
  /// where an earlier try ended. Never throws.
  Future<void> load();

  void cancel();

  /// Deletes the piste map of [PisteMapView.here] from the phone.
  Future<void> remove();
}

/// For the demo and for platforms without piste maps.
class NoPisteMaps implements PisteMapController {
  const NoPisteMaps();

  @override
  ValueListenable<PisteMapView> get view => const AlwaysStoppedAnimation(PisteMapView());
  @override
  void lookAt(GeoPoint center) {}
  @override
  Future<void> load() async {}
  @override
  void cancel() {}
  @override
  Future<void> remove() async {}
}

// ------------------------------------------------------------- ski patrols

/// The phone numbers of ski patrols, which are there without reception.
abstract class PatrolController {
  /// Those this project publishes, each from a page of its ski area.
  ValueListenable<SkiPatrolList> get known;

  /// Those typed in on this phone. They stay on it.
  ValueListenable<List<SkiPatrol>> get own;

  /// Looks for corrections, at most once a day.
  Future<void> refresh();

  /// In place of the one with the same id.
  void save(SkiPatrol patrol);
  void remove(String id);
}

class NoPatrols implements PatrolController {
  const NoPatrols();

  @override
  ValueListenable<SkiPatrolList> get known => const AlwaysStoppedAnimation(SkiPatrolList());
  @override
  ValueListenable<List<SkiPatrol>> get own => const AlwaysStoppedAnimation([]);
  @override
  Future<void> refresh() async {}
  @override
  void save(SkiPatrol patrol) {}
  @override
  void remove(String id) {}
}

// ----------------------------------------------------------------- settings

enum ThemeChoice { system, light, dark }

/// How steepness is coloured on the map and in charts.
enum SteepnessColors { greenToRed, blueToRed, yellowToViolet, blues, grayToRed }

enum Units { metric, imperial }

/// The parts of the screens that can be hidden. A number is then gone everywhere. All of it is
/// recorded all the same.
enum ShownPart {
  speed,
  distance,

  /// With the number of runs and lifts.
  descent,
  steepness,
  altitude,
  time,

  /// The numbers above the map of Together.
  onMap,

  /// The runs, lifts and breaks of a day.
  timeline,
  charts,
  fastest,
  bests;

  /// What the simple mode leaves out: all but the top speed and the distance.
  static const simple = {
    descent,
    steepness,
    altitude,
    time,
    onMap,
    timeline,
    charts,
    fastest,
    bests,
  };
}

class AppSettings {
  const AppSettings({
    this.name = '',
    this.color = 0x1E88E5,
    this.maxDifficulty = Difficulty.advanced,
    this.pisteAsked = false,
    this.skiTimesAsked = false,
    this.theme = ThemeChoice.system,
    this.units = Units.metric,
    this.language = '',
    this.steepness = SteepnessColors.greenToRed,
    this.fadeHarder = false,
    this.showSkiRoutes = true,
    this.hidden = const {},
    this.slopeInPercent = false,
    this.joinShortBreaks = false,
    this.lastServer = '',
    this.shareLiftTimes = true,
    this.keepScreenOn = false,
    this.onboardingDone = false,
    this.panelLow = false,
    this.refused = const {},
  });

  final String name;
  final int color;
  final Difficulty maxDifficulty;

  /// The question about it was on the screen once, or it was chosen by hand.
  final bool pisteAsked;

  /// The ski times were set once, or the offer to do so was closed.
  final bool skiTimesAsked;
  final ThemeChoice theme;
  final Units units;

  /// "de", or empty for the language of the phone.
  final String language;
  final SteepnessColors steepness;

  /// Pistes harder than [maxDifficulty] are pale on the map.
  final bool fadeHarder;

  /// Ski routes are on the map. The router avoids them either way.
  final bool showSkiRoutes;

  /// What somebody does not want to see. In a widget ask `context.shows`.
  final Set<ShownPart> hidden;

  /// Nothing but top speed and distance, or even less, which then are shown large. In a widget
  /// ask `context.simple`.
  bool get simple => hidden.containsAll(ShownPart.simple);

  /// Steepness as "36%" instead of "20°".
  final bool slopeInPercent;

  /// Breaks of up to [shortBreak] are shown as part of the run. Only a way to look at a day:
  /// what is stored stays the same.
  final bool joinShortBreaks;

  /// Server typed last, to prefill the field. Empty on first use: the app
  /// names no server of its own.
  final String lastServer;

  /// Send anonymous ride times ("lift X, 7:40") to the group's server.
  final bool shareLiftTimes;
  final bool keepScreenOn;
  final bool onboardingDone;

  /// The panel over the map was left all the way down.
  final bool panelLow;

  /// What somebody chose not to allow. Still shown, but small.
  final Set<RecordingIssue> refused;

  AppSettings copyWith({
    String? name,
    int? color,
    Difficulty? maxDifficulty,
    bool? pisteAsked,
    bool? skiTimesAsked,
    ThemeChoice? theme,
    Units? units,
    String? language,
    SteepnessColors? steepness,
    bool? fadeHarder,
    bool? showSkiRoutes,
    Set<ShownPart>? hidden,
    bool? slopeInPercent,
    bool? joinShortBreaks,
    String? lastServer,
    bool? shareLiftTimes,
    bool? keepScreenOn,
    bool? onboardingDone,
    bool? panelLow,
    Set<RecordingIssue>? refused,
  }) => AppSettings(
    name: name ?? this.name,
    color: color ?? this.color,
    maxDifficulty: maxDifficulty ?? this.maxDifficulty,
    pisteAsked: pisteAsked ?? this.pisteAsked,
    skiTimesAsked: skiTimesAsked ?? this.skiTimesAsked,
    theme: theme ?? this.theme,
    units: units ?? this.units,
    language: language ?? this.language,
    steepness: steepness ?? this.steepness,
    fadeHarder: fadeHarder ?? this.fadeHarder,
    showSkiRoutes: showSkiRoutes ?? this.showSkiRoutes,
    hidden: hidden ?? this.hidden,
    slopeInPercent: slopeInPercent ?? this.slopeInPercent,
    joinShortBreaks: joinShortBreaks ?? this.joinShortBreaks,
    lastServer: lastServer ?? this.lastServer,
    shareLiftTimes: shareLiftTimes ?? this.shareLiftTimes,
    keepScreenOn: keepScreenOn ?? this.keepScreenOn,
    onboardingDone: onboardingDone ?? this.onboardingDone,
    panelLow: panelLow ?? this.panelLow,
    refused: refused ?? this.refused,
  );
}

abstract class SettingsStore {
  ValueListenable<AppSettings> get settings;
  Future<void> update(AppSettings settings);
}

// ------------------------------------------------------------------- routes

/// The routes planned on this phone, and the places marked for them.
class RouteBook {
  const RouteBook({this.saved = const [], this.places = const [], this.following, this.hidden});

  /// Newest first.
  final List<SharedRoute> saved;

  /// Newest first.
  final List<OwnPlace> places;

  /// The one skied today without sharing it.
  final SharedRoute? following;

  /// [SharedRoute.setAt] of the group's route that was taken off this phone's map.
  final DateTime? hidden;

  RouteBook keep(List<SharedRoute> saved) =>
      RouteBook(saved: saved, places: places, following: following, hidden: hidden);

  RouteBook mark(List<OwnPlace> places) =>
      RouteBook(saved: saved, places: places, following: following, hidden: hidden);

  RouteBook follow(SharedRoute? route) =>
      RouteBook(saved: saved, places: places, following: route, hidden: hidden);

  /// Without the group's [route], and without an older own one that would turn up instead.
  /// One for later stays.
  RouteBook hide(SharedRoute route) {
    final isLater = following?.startAt?.isAfter(route.startAt ?? route.setAt) ?? false;
    return RouteBook(
      saved: saved,
      places: places,
      following: isLater ? following : null,
      hidden: route.setAt,
    );
  }

  RouteBook showAll() => RouteBook(saved: saved, places: places, following: following);

  Map<String, Object?> toJson() => {
    'saved': [for (final r in saved) r.toJson()],
    'places': [for (final p in places) p.toJson()],
    'following': ?following?.toJson(),
    'hidden': ?hidden?.millisecondsSinceEpoch,
  };

  static RouteBook fromJson(Map<String, Object?> j) => RouteBook(
    saved: [
      for (final r in j['saved'] as List) SharedRoute.fromJson((r as Map).cast<String, Object?>()),
    ],
    places: [
      // Not there up to 0.3.1.
      for (final p in j['places'] as List? ?? const [])
        OwnPlace.fromJson((p as Map).cast<String, Object?>()),
    ],
    following: j['following'] == null
        ? null
        : SharedRoute.fromJson((j['following'] as Map).cast<String, Object?>()),
    hidden: switch (j['hidden']) {
      final int at => DateTime.fromMillisecondsSinceEpoch(at),
      _ => null,
    },
  );
}

abstract class RouteStore {
  ValueListenable<RouteBook> get book;
  Future<void> update(RouteBook book);
}

// ------------------------------------------------------------------- backup

/// Files with all days, for the person to keep. A backup is read again by
/// [SessionStore.importGpx].
abstract class Backup {
  /// When a backup was saved last, null for never.
  ValueListenable<DateTime?> get lastSaved;

  /// Lets the person save everything there is, but no group. Returns false when they did not.
  Future<bool> save();

  /// The same with one GPX file for each day, for other programs.
  Future<bool> saveGpx();
}

class NoBackup implements Backup {
  const NoBackup();

  @override
  ValueListenable<DateTime?> get lastSaved => const AlwaysStoppedAnimation(null);

  @override
  Future<bool> save() async => false;

  @override
  Future<bool> saveGpx() async => false;
}

// ------------------------------------------------------------------- bundle

/// Everything a screen may need, handed down with an InheritedWidget.
class AppServices {
  const AppServices({
    required this.recorder,
    required this.sessions,
    required this.group,
    required this.mapData,
    required this.settings,
    required this.routes,
    this.backup = const NoBackup(),
    this.offlineMap = const NoOfflineMap(),
    this.pisteMaps = const NoPisteMaps(),
    this.patrols = const NoPatrols(),
    this.skiTimes,
  });

  final RecorderController recorder;
  final SessionStore sessions;
  final GroupController group;
  final MapDataController mapData;
  final SettingsStore settings;
  final RouteStore routes;
  final Backup backup;
  final OfflineMapController offlineMap;
  final PisteMapController pisteMaps;
  final PatrolController patrols;

  /// Null where the phone does not let an app start by itself (iPhone).
  final SkiTimesController? skiTimes;
}
