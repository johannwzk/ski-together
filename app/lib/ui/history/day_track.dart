import 'package:ski_core/ski_core.dart';

/// A day as the pages about it need it: measured once, then looked up. Moments
/// are seconds since the start of the [profile], shared by map, slider and charts.
class DayTrack {
  DayTrack(this.points, this.segments, {this.heights = Heights.none, this.here});

  final List<TrackPoint> points;
  final List<Segment> segments;

  /// Of the ground: they say how steep it was.
  final Heights heights;

  /// Where the person is now, while the day is still being recorded.
  final GeoPoint? here;

  late final TrackProfile profile = TrackProfile(points, heights: heights);

  double get end => profile.seconds;
  double startOf(int index) => _inside(segments[index].start);
  double endOf(int index) => _inside(segments[index].end);
  double _inside(DateTime t) => profile.secondsAt(t).clamp(0, end);

  /// The run, lift or break at a moment; null in a pause of the recording.
  int? segmentAt(double seconds) {
    final time = profile.start.add(Duration(milliseconds: (seconds * 1000).round()));
    final i = segments.lastIndexWhere((s) => !s.start.isAfter(time));
    return i < 0 || segments[i].end.isBefore(time) ? null : i;
  }

  SkiMap? _partsMap;
  final _parts = <int, List<Segment>>{};

  /// The pistes of a run one after the other.
  List<Segment> partsOf(int index, SkiMap map) {
    if (!identical(map, _partsMap)) _parts.clear();
    _partsMap = map;
    return _parts[index] ??= _cut(segments[index], map);
  }

  List<Segment> _cut(Segment s, SkiMap map) =>
      s.kind != SegmentKind.run || s.endIndex >= points.length ? [s] : runParts(points, s, map);

  Segment? partAt(double seconds, SkiMap map) {
    final index = segmentAt(seconds);
    if (index == null) return null;
    final time = profile.start.add(Duration(milliseconds: (seconds * 1000).round()));
    final parts = partsOf(index, map);
    return parts.lastWhere((p) => !p.start.isAfter(time), orElse: () => parts.first);
  }
}
