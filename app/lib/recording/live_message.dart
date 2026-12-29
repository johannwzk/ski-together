import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/json_codec.dart';

/// Turns snapshots into small messages for the screens' isolate. Segments are
/// sent only from the first one that changed.
class LiveEncoder {
  List<Segment> _sent = const [];

  /// Makes the next message complete.
  void reset() => _sent = const [];

  Json encode(LiveSnapshot s) {
    var from = 0;
    while (from < _sent.length && from < s.segments.length && _same(_sent[from], s.segments[from])) {
      from++;
    }
    _sent = List.of(s.segments);
    return {
      'status': s.status.name,
      'id': s.sessionId,
      'started': s.startedAt?.millisecondsSinceEpoch,
      'last': s.last == null ? null : pointToJson(s.last!),
      'stats': statsToJson(s.stats),
      'activity': s.activity.toJson(),
      'from': from,
      'segments': [for (final g in s.segments.skip(from)) segmentToJson(g)],
      'slope': s.slopeDeg,
      'lift': s.liftFraction,
      'topAt': s.liftTopAt?.millisecondsSinceEpoch,
      'gps': s.gpsOk,
      'saveFailed': s.saveFailed,
      'count': s.pointCount,
    };
  }

  static bool _same(Segment a, Segment b) =>
      a.kind == b.kind &&
      a.startIndex == b.startIndex &&
      a.endIndex == b.endIndex &&
      a.featureId == b.featureId;
}

/// The other end. Returns null when a message before this one was missed.
LiveSnapshot? decodeLive(Json m, LiveSnapshot previous) {
  final from = m['from']! as int;
  if (from > 0 && (previous.sessionId != m['id'] || previous.segments.length < from)) return null;
  final last = m['last'] as Map?;
  return LiveSnapshot(
    status: RecorderStatus.values.byName(m['status']! as String),
    sessionId: m['id'] as String?,
    startedAt: m['started'] == null ? null : utc(m['started']),
    last: last == null ? null : pointFromJson(last.cast()),
    stats: statsFromJson((m['stats']! as Map).cast()),
    activity: Activity.fromJson((m['activity']! as Map).cast()),
    segments: [
      ...previous.segments.take(from),
      for (final g in m['segments']! as List) segmentFromJson((g as Map).cast()),
    ],
    slopeDeg: m['slope'] as double?,
    liftFraction: m['lift'] as double?,
    liftTopAt: m['topAt'] == null ? null : utc(m['topAt']),
    gpsOk: m['gps']! as bool,
    saveFailed: m['saveFailed']! as bool,
    pointCount: m['count']! as int,
  );
}
