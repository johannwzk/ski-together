import 'dart:convert';
import 'dart:io';

import 'package:piste_maps/drawing.dart';
import 'package:piste_maps/pair.dart';
import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

Map<String, Object?> _read(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;

void main() {
  final entries = decodePanoramaList(_read('maps/index.json'));

  test('index.json lists every map', () {
    final files = [
      for (final f in Directory('maps').listSync())
        if (!f.path.endsWith('index.json')) f.uri.pathSegments.last,
    ];
    expect(files, unorderedEquals([for (final e in entries) '${e.id}.json']));
  });

  for (final entry in entries) {
    test('${entry.id} can be released', () {
      final json = _read('maps/${entry.id}.json');
      final map = Panorama.fromJson(json);
      final source = map.source!;
      expect(map.id, entry.id);
      expect(source.file.scheme, 'https');
      expect(source.page.scheme, 'https');
      expect(source.owner, isNotEmpty);
      expect(source.sha256, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(map.lines, isNotEmpty);
      for (final line in map.lines) {
        expect(line.marks.length, greaterThan(1), reason: line.id);
        for (final (i, mark) in line.marks.indexed) {
          expect(mark.t, inInclusiveRange(0, 1), reason: line.id);
          if (i > 0) expect(mark.t, greaterThan(line.marks[i - 1].t), reason: line.id);
          expect(mark.at.x, inInclusiveRange(0, 1), reason: line.id);
          expect(mark.at.y, inInclusiveRange(0, map.ratio), reason: line.id);
        }
      }
    });
  }

  test('reads the lines of a page by style, inside the frame only', () {
    const svg = '''
<svg viewBox="0 0 200 100">
<path fill="none" stroke-width="2" stroke="rgb(100%, 0%, 0%)" d="M 20 10 L 100 10 L 180 90"/>
<path fill="none" stroke-width="1" stroke="rgb(0%, 0%, 0%)" stroke-dasharray="3" d="M 40 40 L 60 40 L 190 40" transform="matrix(1, 0, 0, 1, 0, 10)"/>
</svg>''';
    final lines = readLines(svg, PictureFrame(0, 0, 100, 100));
    expect(lines.map((l) => l.style), ['#ff0000/2.00', '#000000/1.00/dash']);
    expect(lines.first.points, const [PicturePoint(0.2, 0.1), PicturePoint(1, 0.1)]);
    expect(lines.last.points, const [PicturePoint(0.4, 0.5), PicturePoint(0.6, 0.5)]);
  });

  test('finds a piste that runs back over its own line', () {
    // 1 km straight down the mountain.
    const geo = [GeoPoint(47, 10), GeoPoint(46.991, 10)];
    PictureLine line(List<(double, double, double)> marks) => PictureLine(
      id: 'w1',
      marks: [for (final (t, x, y) in marks) (t: t, at: PicturePoint(x, y))],
      lengthM: 1000,
    );
    expect(foldedM(line([(0, 0.5, 0.1), (1, 0.5, 0.2)]), geo), 0);
    expect(foldedM(line([(0, 0.5, 0.1), (0.5, 0.5, 0.2), (1, 0.5, 0.1)]), geo), greaterThan(300));
    // Stands still for the lower half.
    expect(foldedM(line([(0, 0.5, 0.1), (0.5, 0.5, 0.2), (1, 0.5, 0.2)]), geo), greaterThan(300));
  });
}
