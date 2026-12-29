import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

const _m = 1 / 111195.08;

/// Metres east and north of a place in the Alps.
GeoPoint at(double x, double y) =>
    GeoPoint(47 + y * _m, 10.5 + x * _m / math.cos(47 * math.pi / 180));

List<GeoPoint> way(List<(double, double)> points) => [for (final (x, y) in points) at(x, y)];

/// Sharpest corner of a line in degrees.
double sharpest(List<GeoPoint> line) {
  var most = 0.0;
  double heading(GeoPoint a, GeoPoint b) =>
      math.atan2((b.lon - a.lon) * math.cos(47 * math.pi / 180), b.lat - a.lat) * 180 / math.pi;
  for (var i = 1; i + 1 < line.length; i++) {
    final turn = (heading(line[i], line[i + 1]) - heading(line[i - 1], line[i])).abs() % 360;
    most = math.max(most, math.min(turn, 360 - turn));
  }
  return most;
}

double farthestFrom(List<GeoPoint> true_, List<GeoPoint> drawn) =>
    drawn.map((p) => projectOnLine(p, true_)!.distanceM).reduce(math.max);

void main() {
  group('roundedLine', () {
    final bends = way([(0, 0), (40, -30), (90, -35), (120, -80), (80, -120), (90, -180)]);

    test('goes through its ends and the fixed points', () {
      final drawn = roundedLine(bends, fixed: {bends[2]}).points;
      expect(drawn, contains(bends[2]));
      expect((drawn.first, drawn.last), (bends.first, bends.last));
    });

    test('makes corners gentle and stays close', () {
      final drawn = roundedLine(bends).points;
      expect(sharpest(bends), greaterThan(60));
      expect(sharpest(drawn), lessThan(30));
      expect(farthestFrom(bends, drawn), lessThan(8.5));
    });

    test('tight hairpins stay within a few metres', () {
      final hairpin = way([(0, 0), (120, -20), (125, -28), (5, -45), (0, -55), (120, -75)]);
      final drawn = roundedLine(hairpin).points;
      expect(farthestFrom(hairpin, drawn), lessThan(8.5));
      // Nor do they lose their tip.
      expect(farthestFrom(drawn, hairpin), lessThan(8.5));
    });

    test('lifts stay straight, and so does the middle of a long stretch', () {
      expect(roundedLine(way([(0, 0), (900, 400)])).points, hasLength(2));
      final pylons = way([(0, 0), (90, 40), (180, 80), (270, 120)]);
      expect(farthestFrom(way([(0, 0), (270, 120)]), roundedLine(pylons).points), lessThan(0.1));
      final long = roundedLine(way([(0, 0), (60, 60), (660, 60), (720, 0)])).points;
      for (final p in long) {
        final x = (p.lon - 10.5) / _m * math.cos(47 * math.pi / 180);
        if (x > 150 && x < 570) expect(distanceM(p, at(x, 60)), lessThan(0.1));
      }
    });

    test('says how far along the true line each point is', () {
      final line = roundedLine(bends);
      expect(line.alongM, hasLength(line.points.length));
      expect(line.alongM.last, closeTo(lineLengthM(bends), 0.5));
      for (var i = 1; i < line.alongM.length; i++) {
        expect(line.alongM[i], greaterThan(line.alongM[i - 1]));
      }
    });

    test('closed outlines are round at their start too', () {
      final ring = way([(0, 0), (60, 0), (60, -60), (0, -60), (0, 0)]);
      final drawn = roundedLine(ring).points;
      expect(drawn.last, drawn.first);
      expect(sharpest([drawn[drawn.length - 2], ...drawn.take(2)]), lessThan(40));
    });

    test('survives doubled points and short lines', () {
      expect(roundedLine(const []).points, isEmpty);
      expect(roundedLine(way([(1, 1)])).points, hasLength(1));
      final drawn = roundedLine(way([(0, 0), (0, 0), (50, 10), (50, 10), (0, 0)])).points;
      expect(drawn.every((p) => p.lat.isFinite && p.lon.isFinite), isTrue);
    });
  });

  group('roundedLines', () {
    final piste = way([(0, 0), (60, -30), (90, -90), (60, -150), (90, -210)]);
    List<List<GeoPoint>> drawn(List<List<GeoPoint>> lines, [List<GeoPoint> stations = const []]) =>
        [for (final l in roundedLines(lines, stations: stations)) l.points];

    test('lines that share a point still do', () {
      final other = way([(200, -40), (90, -90), (-50, -100)]);
      final both = drawn([piste, other]);
      expect(both[0], contains(at(90, -90)));
      expect(both[1], contains(at(90, -90)));
    });

    test('a line that ends between two points of another still meets it', () {
      final end = way([(200, -40), (120, -70), (75, -120)]);
      final both = drawn([piste, end]);
      expect(both[0], contains(end.last));
      expect(both[1].last, end.last);
    });

    test('a station in the middle of a piste stays on it', () {
      expect(drawn([piste], [at(75.3, -60)])[0], contains(at(75.3, -60)));
    });
  });

  group('labelBases', () {
    test('finds the straight stretches of a winding piste, longest first', () {
      final line = way([(0, 0), (200, 5), (210, -40), (180, -80), (180, -400)]);
      final bases = labelBases(line);
      expect(bases, hasLength(2));
      expect(lineLengthM(bases.first), closeTo(320, 5));
      expect(lineLengthM(bases.last), closeTo(200, 5));
    });

    test('has no place for a name on a piste that only bends', () {
      final circle = [
        for (var a = 0; a <= 360; a += 15)
          at(60 * math.cos(a * math.pi / 180), 60 * math.sin(a * math.pi / 180)),
      ];
      expect(labelBases(circle), isEmpty);
    });

    test('lies above the line, whichever way it runs', () {
      final line = way([(0, 0), (150, 6), (300, 0)]);
      for (final l in [line, line.reversed.toList()]) {
        final base = labelBases(l).single;
        expect(base.every((p) => p.lat >= at(0, 5.5).lat), isTrue);
      }
    });
  });

  test('pisteSign sorts number and name', () {
    ({String number, String name}) sign(String? ref, String? name) => pisteSign(
      Piste(id: 'p', ref: ref, name: name, difficulty: Difficulty.easy, line: way([(0, 0), (9, 9)])),
    );
    expect(sign('30', 'Versingabfahrt'), (number: '30', name: 'Versingabfahrt'));
    expect(sign(null, '12'), (number: '12', name: ''));
    expect(sign('14a', '14a'), (number: '14a', name: ''));
    expect(sign(null, 'Piste 31 - Ascherhüttenabfahrt'), (number: '31', name: 'Ascherhüttenabfahrt'));
    expect(sign('4', '4 Panorama'), (number: '4', name: 'Panorama'));
    expect(sign('12, 11', null), (number: '12/11', name: ''));
    expect(sign(null, '7 Zwerge'), (number: '', name: '7 Zwerge'));
    expect(sign('1', 'Idalpe, 1'), (number: '1', name: 'Idalpe'));
    expect(sign('5', '30 Variante'), (number: '5', name: '30 Variante'));
    expect(sign(null, null), (number: '', name: ''));
  });
}
