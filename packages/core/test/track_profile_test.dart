import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_map.dart';

void main() {
  // 1000 m down the slope of 14°, 5 m/s, a fix each second.
  final points = trackAlong([at(0, 1000), at(0, 0)]);
  final profile = TrackProfile(points);

  test('knows every moment, also between two fixes', () {
    final m = profile.at(100.5);
    expect(m.time, points.first.time.add(const Duration(milliseconds: 100500)));
    expect(m.speed, closeTo(5, 0.3));
    expect(m.ele, closeTo(1500 + 497.5 * 0.25, 1));
    expect(m.slopeDeg, closeTo(14, 0.5));
    expect(distanceM(m.geo, at(0, 497.5)), lessThan(1));
    expect(profile.secondsAtDistance(m.distanceM), closeTo(100.5, 0.01));
  });

  test('stays inside the track', () {
    expect(profile.at(-5).time, points.first.time);
    expect(profile.at(1e6).time, points.last.time);
    expect(profile.secondsAt(points.last.time), profile.seconds);
    expect(profile.secondsAtDistance(-1), 0);
    expect(profile.secondsAtDistance(1e6), profile.seconds);
    expect(profile.indexAt(-1), 0);
    expect(profile.indexAt(1e6), profile.length - 1);
  });

  test('standing has no steepness', () {
    final last = points.last;
    final standing = [
      ...points,
      for (var i = 1; i <= 60; i++)
        TrackPoint(
          time: last.time.add(Duration(seconds: i)),
          lat: last.lat,
          lon: last.lon,
          ele: last.ele,
        ),
    ];
    final rest = TrackProfile(standing).at(230);
    expect(rest.slopeDeg, isNull);
    expect(rest.speed, closeTo(0, 0.1));
  });

  test('a part of the track counts from its own start', () {
    final series = profile.series(from: 50, to: 100, maxPoints: 10);
    expect(series, hasLength(10));
    expect(series.first.distanceM, 0);
    expect(series.first.elapsed, Duration.zero);
    expect(series.last.elapsed, const Duration(seconds: 50));
  });

  test('without points there is nothing', () {
    expect(TrackProfile(const []).length, 0);
    expect(TrackProfile(const []).series(), isEmpty);
  });

  test('a full day is measured at once', () {
    final day = [
      for (var i = 0; i < 30000; i++)
        points[i % points.length].copyAt(points.first.time.add(Duration(seconds: i))),
    ];
    final watch = Stopwatch()..start();
    final p = TrackProfile(day);
    final built = watch.elapsedMilliseconds;
    watch.reset();
    for (var i = 0; i < 10000; i++) {
      p.at(i * 2.9);
    }
    printOnFailure('built in $built ms, 10,000 moments in ${watch.elapsedMilliseconds} ms');
    expect(built, lessThan(3000));
    expect(watch.elapsedMilliseconds, lessThan(500));
  });
}

extension on TrackPoint {
  TrackPoint copyAt(DateTime time) => TrackPoint(time: time, lat: lat, lon: lon, ele: ele);
}
