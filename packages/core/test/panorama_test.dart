import 'dart:convert';
import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_map.dart';

/// Where the painter of an invented panorama put a place: far slopes smaller, nothing to scale.
PicturePoint painted(double x, double y) {
  final far = y / 3000;
  return PicturePoint(
    0.5 + (x - 1500) / (4000 + 1500 * far),
    0.6 - 0.45 * math.sqrt(far.clamp(0, 1)),
  );
}

PictureLine paired(String id, List<(double, double)> line) {
  final geo = [for (final (x, y) in line) at(x, y)];
  final length = lineLengthM(geo);
  var along = 0.0;
  return PictureLine(
    id: id,
    lengthM: length,
    marks: [
      for (final (i, (x, y)) in line.indexed)
        (t: (along += i == 0 ? 0 : distanceM(geo[i - 1], geo[i])) / length, at: painted(x, y)),
    ],
  );
}

const _lift = [(500.0, 100.0), (900.0, 1100.0), (1300.0, 2100.0)];
const _blue = [(1300.0, 2100.0), (1500.0, 1500.0), (1200.0, 900.0), (500.0, 100.0)];
const _red = [(1300.0, 2100.0), (2100.0, 1600.0), (2400.0, 800.0), (2500.0, 100.0)];
const _secret = [(1300.0, 2100.0), (300.0, 1900.0), (-600.0, 1700.0)];

List<GeoPoint> _geo(List<(double, double)> line) => [for (final (x, y) in line) at(x, y)];

final _map = mapOf(
  lifts: [lift('lift', _geo(_lift))],
  pistes: [
    piste('blue', _geo(_blue)),
    piste('red', _geo(_red), difficulty: Difficulty.intermediate),
    piste('secret', _geo(_secret)),
  ],
);

final _panorama = Panorama(
  id: 'invented',
  name: 'Testberg',
  ratio: 0.7,
  lines: [paired('lift', _lift), paired('blue', _blue), paired('red', _red)],
);

final _placer = PanoramaPlacer(_panorama, _map);

Matcher _near(PicturePoint p, double widths) =>
    predicate<PicturePoint>((q) => p.distanceTo(q) <= widths, 'within $widths of $p');

void main() {
  group('places', () {
    test('on a paired line go as far along the painted one', () {
      final place = _placer.place(at(910, 1105))!;
      expect(place.on, 'lift');
      expect(place.at, _near(painted(900, 1100), 0.004));
    });

    test('follow the lift somebody is known to ride, not the piste below it', () {
      // Where both leave the valley station.
      final p = at(545, 170);
      expect(_placer.place(p, on: 'lift')!.on, 'lift');
      expect(_placer.place(p, on: 'blue')!.on, 'blue');
    });

    test('between paired lines are guessed close enough', () {
      final place = _placer.place(at(1620, 1450))!;
      expect(place.on, isNull);
      expect(place.at, _near(painted(1620, 1450), math.min(0.03, place.errorWidths + 0.01)));
    });

    test('far from everything known are not shown', () {
      expect(_placer.place(at(12000, 9000)), isNull);
      expect(_placer.place(at(-3000, 1000)), isNull);
    });

    test('on a piste that is not paired are not put on a neighbour', () {
      final place = _placer.place(at(1270, 2094));
      expect(place?.on, isNot('blue'));
      expect(_placer.place(at(-590, 1702)), isNull);
    });
  });

  group('the other way round', () {
    test('a tap finds the lift or piste and the real place on it', () {
      final touch = _placer.touch(painted(2400, 800), withinWidths: 0.01).first;
      expect(touch.id, 'red');
      expect(distanceM(touch.geo, at(2400, 800)), lessThan(5));
    });

    test('a tap beside everything finds nothing', () {
      expect(_placer.touch(const PicturePoint(0.95, 0.05), withinWidths: 0.02), isEmpty);
    });
  });

  test('a route runs along the painted lines', () {
    final course = _placer.course([..._geo(_lift), ..._geo(_red).skip(1)]);
    expect(course, hasLength(1));
    for (final (x, y) in [..._lift, ..._red]) {
      expect(course.single, contains(_near(painted(x, y), 0.001)));
    }
    expect(course.single.first, _near(painted(500, 100), 0.001));
    expect(course.single.last, _near(painted(2500, 100), 0.001));
  });

  test('a route does not follow the neighbours of what is not paired', () {
    final parts = _placer.course(_geo(_secret));
    for (final p in parts.expand((part) => part)) {
      expect(p, _near(painted(1300, 2100), 0.02));
    }
  });

  test('a route breaks off where nothing is known', () {
    final last = _placer.course(_geo(_secret)).lastOrNull?.last;
    expect(last == null || last.distanceTo(painted(-600, 1700)) > 0.05, isTrue);
  });

  test('a piste with another course by now is left out', () {
    final moved = mapOf(
      lifts: _map.lifts,
      pistes: [
        piste('blue', _geo([..._blue, (500, -400)])),
        piste('red', _geo(_red)),
      ],
    );
    expect(PanoramaPlacer(_panorama, moved).pairedIds, unorderedEquals(['lift', 'red']));
  });

  group('files', () {
    Object? through(Object? json) => jsonDecode(jsonEncode(json));

    test('keep what is needed', () {
      final source = PanoramaSource(
        file: Uri.parse('https://example.com/map.pdf'),
        page: Uri.parse('https://example.com/map'),
        owner: 'Testbergbahnen',
        bytes: 1234,
        sha256: 'abc',
        pdfPage: 2,
        crop: const [0, 0, 0.8, 1],
      );
      final before = Panorama(
        id: 'x',
        name: 'Testberg',
        ratio: 0.7,
        season: '2026/27',
        source: source,
        lines: _panorama.lines,
        points: [(geo: at(0, 0), at: const PicturePoint(0.1, 0.5))],
      );
      final after = Panorama.fromJson(through(before.toJson())! as Map<String, Object?>);
      expect(after.toJson(), before.toJson());
      expect(after.source!.crop, source.crop);
      expect(
        PanoramaPlacer(after, _map).place(at(900, 1100))!.at,
        _near(painted(900, 1100), 0.001),
      );
    });

    test('damaged or newer ones are refused', () {
      final json = _panorama.toJson();
      expect(() => Panorama.fromJson({...json, 'v': 2}), throwsFormatException);
      expect(() => Panorama.fromJson({...json, 'ratio': 'wide'}), throwsFormatException);
      expect(
        () => Panorama.fromJson({
          ...json,
          'lines': {
            'lift': [100, 500, 1, 1, 200, 2, 2],
          },
        }),
        throwsFormatException,
      );
      expect(() => decodePanoramaList({'v': 1, 'maps': 7}), throwsFormatException);
    });

    test('the list tells where there is a panorama', () {
      final all = PanoramaEntry.of(_panorama, _map);
      final small = PanoramaEntry(
        id: 'small',
        name: 'Small',
        southWest: at(400, 50),
        northEast: at(700, 300),
      );
      final list = decodePanoramaList(
        through(encodePanoramaList([all, small]))! as Map<String, Object?>,
      );
      expect(panoramaAt(list, at(2000, 1000))?.id, 'invented');
      expect(panoramaAt(list, at(500, 150))?.id, 'small');
      expect(panoramaAt(list, at(9000, 1000)), isNull);
    });
  });
}
