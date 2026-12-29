import 'geo.dart';
import 'models.dart';
import 'ski_map.dart';
import 'spatial.dart';

const _longestWait = Duration(minutes: 5);
const _stationM = 80.0;

/// Whether the break at [index] was a short stop at the bottom of a lift, so
/// most likely a queue or waiting for friends.
///
/// While the next lift is not known yet, [here] tells whether one starts there.
bool isWait(List<Segment> segments, int index, {GeoPoint? here, SkiMap? map}) {
  final stop = segments[index];
  if (stop.kind != SegmentKind.rest || stop.duration >= _longestWait) return false;
  if (index + 1 < segments.length) return segments[index + 1].kind == SegmentKind.lift;
  if (here == null || map == null) return false;
  return MapIndex.of(map).lifts
      .near(here, _stationM)
      .any((i) => distanceM(map.lifts[i].bottom, here) <= _stationM);
}
