import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../format.dart';
import '../strings.dart';
import 'ride_speed.dart';

/// Positions older than this are shown grey, with their age.
const oldAfter = Duration(minutes: 3);

/// From here on it is said that a place is only estimated.
const _silentAfter = Duration(minutes: 2);

/// Percent from which on the others are told.
const lowBattery = 20;

bool isOld(LivePosition p) => uiNow().difference(p.time) > oldAfter;

/// Where somebody who has called for help is: the newest their phone has told.
({GeoPoint geo, double? accuracy, DateTime time})? helpPlace(Member member) {
  final help = member.help;
  if (help == null) return null;
  final p = member.paused ? null : member.position;
  if (help.place case final place? when p == null || !p.time.isAfter(help.at)) {
    return (geo: place, accuracy: help.accuracy, time: help.at);
  }
  return p == null ? null : (geo: p.geo, accuracy: p.accuracy, time: p.time);
}

/// What the friends' own rides tell of the lifts.
final _speeds = Expando<RideSpeeds>();

/// Where a friend probably is now, or was [at] another time; null when they show no position.
Forecast? forecastOf(Member member, MapDataController mapData, {DateTime? at}) {
  final p = member.position;
  if (p == null || member.paused) return null;
  final map = mapData.view.value.map;
  final speeds = (_speeds[mapData] ??= RideSpeeds())..see(member.id, p, map);
  return forecast(
    p,
    map,
    at ?? uiNow(),
    liftRide: (lift) {
      final e = mapData.liftEstimate(lift);
      final measured = switch (e.source) {
        LiftEstimateSource.mine || LiftEstimateSource.group => true,
        LiftEstimateSource.mapData || LiftEstimateSource.guess => false,
      };
      final usual = LiftRideEstimate(
        seconds: e.seconds,
        fromMapData: e.source == LiftEstimateSource.mapData,
        fromSamples: measured,
        samples: e.samples,
      );
      return speeds.estimate(member.id, lift, usual);
    },
  );
}

/// There was no news for so long that their place is rather a guess.
bool isGuess(Forecast forecast) => switch (forecast.state) {
  ForecastState.estimated || ForecastState.due => forecast.age >= _silentAfter,
  _ => false,
};

/// They have called for help, or may have had an accident: seen first, wherever one looks.
bool isInNeed(Member member, GroupState? group) =>
    member.help != null || (group?.possibleAccident(member) ?? false);

/// A friend at this moment, in words.
class FriendNow {
  FriendNow(this.member, this.mapData, this.fmt, {this.group})
    : forecast = forecastOf(member, mapData);

  final Member member;
  final MapDataController mapData;
  final Fmt fmt;
  final GroupState? group;
  final Forecast? forecast;

  LivePosition? get _position => forecast == null ? null : member.position;
  SkiMap get _map => mapData.view.value.map;

  /// They have called for help, which counts more than anything else.
  bool get needsHelp => member.help != null;

  /// Their phone had a hard knock on the way down, and they have not moved since.
  bool get possibleAccident => group?.possibleAccident(member) ?? false;

  /// Nobody can tell where they are now.
  bool get isLost =>
      forecast == null ? !member.follower : _state == ForecastState.unknown && isOld(_position!);

  /// Nothing that matters now.
  bool get isFaded => !needsHelp && (member.away || isLost);

  ForecastState? get _state => forecast?.state;

  /// On the way to the end of a lift or piste.
  bool get isMoving => switch (_state) {
    ForecastState.live || ForecastState.estimated => forecast!.arrival != null,
    _ => false,
  };

  bool get isDue => _state == ForecastState.due;

  /// How long until they are at [end].
  Measure? get timeLeft =>
      isMoving ? fmt.minutesLeft(forecast!.arrival!.difference(uiNow()), about: true) : null;

  /// "Top of Versingbahn": where the lift or piste ends.
  String? get end {
    if (forecast?.end == null) return null;
    if (forecast!.lift case final lift?) return S.liftTop(liftTitle(lift));
    return S.pisteBottom(pisteTitle(forecast!.piste!));
  }

  /// What they are doing, in one line.
  String get status {
    if (member.help case final help?) return S.friendNeedsHelp(fmt.ago(help.at));
    if (member.awaySince case final since?) return S.sittingOut(fmt.time(since));
    final f = forecast;
    if (f == null) {
      if (member.paused) return S.pausedSharing;
      return member.follower ? S.follower : S.noPositionYet;
    }
    return switch (f.state) {
      ForecastState.live || ForecastState.estimated => _on(f),
      ForecastState.due => S.probablyAt(end!),
      ForecastState.standing => _standing(f),
      ForecastState.unknown => isLost ? _silent : _activity,
    };
  }

  /// Something about the phone that one should know, and whether it is urgent.
  ({String text, bool urgent})? get hint {
    if (possibleAccident) return (text: S.possibleAccident, urgent: true);
    final p = _position;
    if (p == null || (!needsHelp && (member.away || isLost))) return null;
    if (p.batterySaver && uiNow().difference(p.time) >= _silentAfter) {
      return (text: S.lastSeenBatterySaver(fmt.ago(p.time)), urgent: false);
    }
    final battery = p.battery;
    if (battery != null && battery <= lowBattery) {
      return (text: S.lowBattery(battery), urgent: true);
    }
    if (needsHelp) return null;
    if (!isGuess(forecast!)) return null;
    return (text: S.estimatedSince(fmt.ago(p.time)), urgent: false);
  }

  String _on(Forecast f) =>
      f.lift != null ? S.onLift(liftTitle(f.lift!)) : S.skiingOn(pisteTitle(f.piste!));

  String _standing(Forecast f) {
    if (f.lift != null) return S.standingOnLift(liftTitle(f.lift!));
    if (f.piste != null) return S.stoppedOn(pisteTitle(f.piste!));
    if (possibleAccident) return _seen;
    final since = member.position!.activity?.since;
    final long = since == null ? Duration.zero : uiNow().difference(since);
    return long.inMinutes < 1 ? S.takingBreak : S.takingBreakSince(fmt.minutes(long));
  }

  /// The position is old: how old, and what they were doing.
  String get _silent {
    final p = _position!;
    final ago = fmt.ago(p.time);
    if (p.batterySaver) return S.lastSeenBatterySaver(ago);
    final battery = p.battery;
    // Most likely the reason for the silence.
    if (battery != null && battery <= lowBattery) return S.lastSeenBattery(ago, battery);
    final on = _featureName;
    return on == null ? S.lastSeen(ago) : S.lastSeenOn(ago, on);
  }

  /// What may be behind a knock, or behind a silence when their phone has given no reason.
  String? get guess {
    if (possibleAccident) return S.possibleAccidentText;
    final p = _position;
    if (p == null || !isLost || p.batterySaver || (p.battery ?? 100) <= lowBattery) return null;
    return S.silentGuess;
  }

  /// Off the known lifts and pistes there is only what their phone says.
  String get _activity {
    final name = _featureName;
    return switch (_position!.activity?.kind) {
      ActivityKind.lift => name == null ? S.onALift : S.onLift(name),
      ActivityKind.run => name == null ? S.skiingOff : S.skiingOn(name),
      ActivityKind.rest when !possibleAccident => S.takingBreak,
      _ => _seen,
    };
  }

  String get _seen => S.seen(fmt.ago(_position!.time));

  String? get _featureName {
    final activity = _position!.activity;
    return _map.featureTitle(activity?.featureId) ?? activity?.featureName;
  }
}
