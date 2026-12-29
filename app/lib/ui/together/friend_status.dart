import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../format.dart';
import '../strings.dart';

/// Positions older than this are shown grey, with their age.
const oldAfter = Duration(minutes: 3);

/// Percent from which on the others are told.
const lowBattery = 20;

bool isOld(LivePosition p) => uiNow().difference(p.time) > oldAfter;

/// "On Versingbahn, top in 3 min": what a friend is doing, in one line.
String friendStatus(Member member, MapDataController mapData, Fmt fmt) {
  final p = member.position;
  if (member.awaySince case final since?) return S.sittingOut(fmt.time(since));
  if (member.follower && p == null) return S.follower;
  if (member.paused) return S.pausedSharing;
  if (p == null) return S.noPositionYet;
  if (isOld(p)) {
    final battery = p.battery;
    // Most likely the reason for the silence.
    return battery != null && battery <= lowBattery
        ? S.lastSeenBattery(fmt.ago(p.time), battery)
        : S.lastSeen(fmt.ago(p.time));
  }
  return activityText(p.activity, p.geo, p.time, mapData, fmt);
}

String activityText(
  Activity? activity,
  GeoPoint at,
  DateTime time,
  MapDataController mapData,
  Fmt fmt,
) {
  final map = mapData.view.value.map;
  final name = map.featureTitle(activity?.featureId) ?? activity?.featureName;
  switch (activity?.kind) {
    case ActivityKind.lift:
      if (name == null) return S.onALift;
      final lift = map.liftById[activity!.featureId];
      final progress = lift == null
          ? null
          : liftProgress(lift, at, time, rideSeconds: mapData.liftEstimate(lift).seconds);
      if (progress == null) return S.onLift(name);
      return S.onLiftTop(name, fmt.minutes(progress.topAt.difference(uiNow())));
    case ActivityKind.run:
      return name == null ? S.skiingOff : S.skiingOn(name);
    case ActivityKind.rest:
      final since = activity!.since;
      final long = since == null ? Duration.zero : uiNow().difference(since);
      return long.inMinutes < 1 ? S.takingBreak : S.takingBreakSince(fmt.minutes(long));
    case ActivityKind.unknown || null:
      return S.seen(fmt.ago(time));
  }
}
