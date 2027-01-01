import 'geo.dart';
import 'ski_map.dart' show Difficulty;

/// One recorded GPS fix.
class TrackPoint {
  const TrackPoint({
    required this.time,
    required this.lat,
    required this.lon,
    this.ele,
    this.speed,
    this.accuracy,
    this.pressure,
  });

  /// Always UTC.
  final DateTime time;
  final double lat;
  final double lon;

  /// Metres above sea level.
  final double? ele;

  /// Speed in m/s as reported by the GPS chip (Doppler). Null for imported
  /// GPX files. Never fill this with a speed derived from positions.
  final double? speed;

  /// Horizontal accuracy in metres (68 %).
  final double? accuracy;

  /// Air pressure in hPa when the phone has a barometer.
  final double? pressure;

  GeoPoint get geo => GeoPoint(lat, lon, ele);
}

enum SegmentKind { lift, run, rest }

/// A stretch of a day: one lift ride, one run or one break.
class Segment {
  const Segment({
    required this.kind,
    required this.startIndex,
    required this.endIndex,
    required this.start,
    required this.end,
    required this.distanceM,
    required this.ascentM,
    required this.descentM,
    this.startEle,
    this.endEle,
    this.maxSpeed,
    this.avgSpeed,
    this.avgSlopeDeg,
    this.maxSlopeDeg,
    this.featureId,
    this.featureName,
    this.featureIds = const [],
    this.pistes = const [],
  });

  final SegmentKind kind;

  /// Inclusive indexes into the session's point list.
  final int startIndex;
  final int endIndex;
  final DateTime start;
  final DateTime end;
  final double distanceM;
  final double ascentM;
  final double descentM;
  final double? startEle;
  final double? endEle;

  /// m/s.
  final double? maxSpeed;

  /// m/s while moving.
  final double? avgSpeed;

  /// Steepness in degrees along the track (runs only).
  final double? avgSlopeDeg;

  /// Steepest sustained stretch (runs only), not a single noisy pair of points.
  final double? maxSlopeDeg;

  /// Main lift or piste this segment was matched to, when the map knows it.
  final String? featureId;
  final String? featureName;

  /// All pistes used in order, for runs that combine several.
  final List<String> featureIds;

  /// What [pisteRides] found for a saved run.
  final List<PisteRide> pistes;

  Duration get duration => end.difference(start);

  /// A lift ridden down, which most people only do to spare themselves the last run.
  bool get isRideDown => kind == SegmentKind.lift && descentM > ascentM;

  Segment copyWith({
    String? featureId,
    String? featureName,
    List<String>? featureIds,
    List<PisteRide>? pistes,
  }) =>
      Segment(
        kind: kind,
        startIndex: startIndex,
        endIndex: endIndex,
        start: start,
        end: end,
        distanceM: distanceM,
        ascentM: ascentM,
        descentM: descentM,
        startEle: startEle,
        endEle: endEle,
        maxSpeed: maxSpeed,
        avgSpeed: avgSpeed,
        avgSlopeDeg: avgSlopeDeg,
        maxSlopeDeg: maxSlopeDeg,
        featureId: featureId ?? this.featureId,
        featureName: featureName ?? this.featureName,
        featureIds: featureIds ?? this.featureIds,
        pistes: pistes ?? this.pistes,
      );
}

/// One piste as it was skied within a run. Says all about the piste itself, so
/// that old days can be compared without the maps of their ski areas.
class PisteRide {
  const PisteRide({
    required this.pisteId,
    required this.difficulty,
    required this.distanceM,
    this.ref,
    this.name,
    this.maxSpeed,
  });

  final String pisteId;
  final Difficulty difficulty;
  final double distanceM;
  final String? ref;
  final String? name;

  /// m/s on this piste alone.
  final double? maxSpeed;
}

/// Totals of a session, a day or any set of segments.
class TrackStats {
  const TrackStats({
    this.runCount = 0,
    this.liftCount = 0,
    this.skiDistanceM = 0,
    this.liftDistanceM = 0,
    this.skiTime = Duration.zero,
    this.liftTime = Duration.zero,
    this.restTime = Duration.zero,
    this.ascentM = 0,
    this.descentM = 0,
    this.maxSpeed,
    this.avgSkiSpeed,
    this.maxEle,
    this.minEle,
    this.maxSlopeDeg,
    this.avgSlopeDeg,
    this.joined,
  });

  final int runCount;
  final int liftCount;
  final double skiDistanceM;
  final double liftDistanceM;
  final Duration skiTime;
  final Duration liftTime;
  final Duration restTime;
  final double ascentM;
  final double descentM;

  /// m/s.
  final double? maxSpeed;
  final double? avgSkiSpeed;
  final double? maxEle;
  final double? minEle;
  final double? maxSlopeDeg;
  final double? avgSlopeDeg;

  /// What is different when short breaks count as skiing. Null in old results.
  final ({int runs, Duration ski, Duration lift, Duration rest})? joined;

  /// The same day with its short breaks counted as skiing. The average speed stays that
  /// while moving.
  TrackStats get withoutShortBreaks {
    final j = joined;
    if (j == null) return this;
    return TrackStats(
      runCount: j.runs,
      liftCount: liftCount,
      skiDistanceM: skiDistanceM,
      liftDistanceM: liftDistanceM,
      skiTime: j.ski,
      liftTime: j.lift,
      restTime: j.rest,
      ascentM: ascentM,
      descentM: descentM,
      maxSpeed: maxSpeed,
      avgSkiSpeed: avgSkiSpeed,
      maxEle: maxEle,
      minEle: minEle,
      maxSlopeDeg: maxSlopeDeg,
      avgSlopeDeg: avgSlopeDeg,
    );
  }

  double get totalDistanceM => skiDistanceM + liftDistanceM;
  Duration get totalTime => skiTime + liftTime + restTime;
}

/// A recorded or imported session with its points.
class Session {
  const Session({required this.id, required this.name, required this.points});

  final String id;
  final String name;
  final List<TrackPoint> points;
}
