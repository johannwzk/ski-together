/// Writes invented days as GPX files into the folder DAYS_OUT.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/demo/demo_trip.dart';

const _access = [DemoLeg.lift('w51842448')];
const _east = [
  DemoLeg.lift('w51842454'),
  DemoLeg.run(['w1016649547']),
  DemoLeg.lift('w51844039'),
  DemoLeg.run(['w254661897', 'w1016649555']),
];
const _west = [
  DemoLeg.lift('w51842454'),
  DemoLeg.run(['w1016649547']),
  DemoLeg.lift('w51844039'),
  DemoLeg.run(['w51844702', 'w1125721392', 'w51844511']),
  DemoLeg.lift('w302156628'),
  DemoLeg.run(['w378888575']),
  DemoLeg.lift('w302156628'),
  DemoLeg.rest(9),
  DemoLeg.run(['w378888575', 'w137171225', 'w137171224']),
];

void main() {
  final out = Platform.environment['DAYS_OUT'];
  test('long days', skip: out == null, () {
    void write(String name, DateTime start, double pace, int seed, List<DemoLeg> legs) {
      final trip = DemoTrip(legs, start, pace: pace, seed: seed);
      final p = trip.points;
      var jump = 0.0;
      for (var i = 1; i < p.length; i++) {
        final d = distanceM(p[i - 1].geo, p[i].geo);
        if (d > jump) jump = d;
      }
      final gpx = writeGpx(name, p);
      File('$out/$name.gpx').writeAsStringSync(gpx);
      final begin = p.first.time, whole = p.last.time.difference(begin).inSeconds;
      double part(DateTime t) => t.difference(begin).inSeconds / whole;
      File('$out/$name.json').writeAsStringSync(
        jsonEncode({
          'points': p.length,
          'seconds': whole,
          'runs': [
            for (final s in trip.segments)
              if (s.kind == SegmentKind.run) [part(s.start), part(s.end)],
          ],
        }),
      );
      // ignore: avoid_print
      print(
        '$name: ${p.length} points, ${(whole / 3600).toStringAsFixed(1)} h, '
        '${gpx.length >> 10} KB, biggest step ${jump.round()} m',
      );
    }

    List<DemoLeg> long(int rounds) => [
      ..._access,
      for (var i = 0; i < rounds; i++) ...[
        ..._east,
        if (i.isOdd) const DemoLeg.rest(35),
        ..._west,
        ..._access,
      ],
    ];
    write('long-a', DateTime.utc(2026, 12, 21, 7, 40), 0.9, 1, long(4));
    write('long-b', DateTime.utc(2026, 12, 22, 7, 45), 0.8, 2, long(4));
    write('long-c', DateTime.utc(2026, 12, 23, 7, 50), 1, 3, long(4));
    write('short-day', DateTime.utc(2026, 12, 20, 9), 1, 4, _east);
  });
}
