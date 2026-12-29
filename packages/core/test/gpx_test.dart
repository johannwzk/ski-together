import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_day.dart';

String gpx11(String body) =>
    '<?xml version="1.0" encoding="UTF-8"?>\n'
    '<gpx version="1.1" creator="test" xmlns="http://www.topografix.com/GPX/1/1">$body</gpx>';

String point(int second, {String inner = '', double lat = 45}) =>
    '<trkpt lat="$lat" lon="0.5"><ele>${1000 + second}</ele>'
    '<time>2026-01-10T08:00:${'$second'.padLeft(2, '0')}Z</time>$inner</trkpt>';

void main() {
  test('reads GPX 1.1 with name, elevation and time', () {
    final tracks = parseGpx(
      gpx11(
        '<trk><name>Day &amp; night</name><trkseg>'
        '${point(0)}${point(5)}</trkseg></trk>',
      ),
    );
    expect(tracks.single.name, 'Day & night');
    final p = tracks.single.points.last;
    expect((p.lat, p.lon, p.ele, p.speed), (45, 0.5, 1005, null));
    expect(p.time, DateTime.utc(2026, 1, 10, 8, 0, 5));
  });

  test('reads GPX 1.0 with a speed tag, byte order mark and prefixes', () {
    final points = parseGpx(
      '\uFEFF<?xml version="1.0"?>\r\n<!-- <trk> in a comment -->\n'
      "<g:gpx version='1.0' xmlns:g='http://www.topografix.com/GPX/1/0'><g:trk><g:trkseg>"
      "<g:trkpt lon='0.5' lat='45'><g:time>2026-01-10T09:00:00+01:00</g:time>"
      '<g:speed>7.5</g:speed></g:trkpt></g:trkseg></g:trk></g:gpx>',
    ).single.points;
    expect(points.single.time, DateTime.utc(2026, 1, 10, 8));
    expect((points.single.speed, points.single.ele), (7.5, null));
  });

  test('joins segments, separates tracks, ignores waypoints and routes', () {
    final tracks = parseGpx(
      gpx11(
        '<wpt lat="1" lon="1"><name>Hut</name></wpt>'
        '<rte><rtept lat="2" lon="2"/></rte>'
        '<trk><name><![CDATA[A <b>]]></name><trkseg>${point(0)}</trkseg>'
        '<trkseg/><trkseg>${point(9)}</trkseg></trk>'
        '<trk><trkseg>${point(20)}</trkseg></trk>',
      ),
    );
    expect([for (final t in tracks) (t.name, t.points.length)], [('A <b>', 2), (null, 1)]);
  });

  test('reads the speed from extensions', () {
    final p = parseGpx(
      gpx11(
        '<trk><trkseg>${point(0, inner: '<extensions>'
            '<ns3:TrackPointExtension><ns3:hr>120</ns3:hr><ns3:speed>3.25</ns3:speed>'
            '</ns3:TrackPointExtension></extensions>')}</trkseg></trk>',
      ),
    );
    expect(p.single.points.single.speed, 3.25);
  });

  test('fills missing times and skips impossible positions', () {
    final points = parseGpx(
      gpx11(
        '<trk><trkseg>${point(0)}'
        '<trkpt lat="45" lon="0.5"/><trkpt lat="95" lon="0"/><trkpt lat="x" lon="0"/>'
        '${point(10)}</trkseg></trk>',
      ),
    ).single.points;
    expect([for (final p in points) p.time.second], [0, 5, 10]);
  });

  test('keeps what is there when the file was cut off', () {
    final whole = gpx11('<trk><trkseg>${point(0)}${point(1)}${point(2)}</trkseg></trk>');
    final cut = whole.substring(0, whole.lastIndexOf('<ele>') + 7);
    expect(parseGpx(cut).single.points, hasLength(2));
  });

  test('refuses anything else', () {
    for (final text in [
      '',
      'hello',
      '{"a": 1}',
      '<html><body>Not found</body></html>',
      gpx11(''),
      gpx11('<trk><trkseg><trkpt lat="45" lon="1"/></trkseg></trk>'),
    ]) {
      expect(() => parseGpx(text), throwsFormatException, reason: text);
    }
  });

  test('an exported day comes back unchanged', () {
    final points = record(ordinaryDay(), Recorder.everySecond).take(500).toList();
    final track = parseGpx(writeGpx('Tom & <Jerry>', points)).single;
    expect(track.name, 'Tom & <Jerry>');
    expect(track.points, hasLength(points.length));
    for (var i = 0; i < points.length; i++) {
      final a = points[i], b = track.points[i];
      expect(b.time, a.time);
      expect(b.lat, closeTo(a.lat, 1e-7));
      expect(b.lon, closeTo(a.lon, 1e-7));
      expect(b.ele, closeTo(a.ele!, 0.01));
      expect(b.speed, closeTo(a.speed!, 0.01));
      expect(b.accuracy, closeTo(a.accuracy!, 0.1));
      expect(b.pressure, closeTo(a.pressure!, 0.001));
    }
  });

  test('reads 25,000 points quickly', () {
    final day = DayBuilder()..rest(25000);
    final text = writeGpx('Long', record(day, Recorder.everySecond));
    final watch = Stopwatch()..start();
    expect(parseGpx(text).single.points, hasLength(25000));
    printOnFailure('${watch.elapsedMilliseconds} ms');
    // About 0.3 s; the limit leaves room for a busy machine.
    expect(watch.elapsedMilliseconds, lessThan(3000));
  });
}
