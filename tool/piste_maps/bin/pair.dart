import 'dart:convert';
import 'dart:io';

import 'package:piste_maps/drawing.dart';
import 'package:piste_maps/measure.dart';
import 'package:piste_maps/pair.dart';
import 'package:ski_core/ski_core.dart';

/// Arguments: recipe.json, folder of map cells, page.svg, page.bbox.html, out.json.
void main(List<String> args) {
  final [recipeFile, cells, svgFile, labelFile, out, ...] = args;
  final recipe = Recipe.fromJson(
    jsonDecode(File(recipeFile).readAsStringSync()) as Map<String, Object?>,
  );
  final map = mergeSkiMaps([
    for (final f in Directory(cells).listSync().whereType<File>())
      decodeSkiMap(jsonDecode(f.readAsStringSync()) as Map<String, Object?>),
  ]);
  final svg = File(svgFile).readAsStringSync();
  final box = RegExp(r'viewBox="0 0 ([\d.]+) ([\d.]+)"').firstMatch(svg)!;
  final width = double.parse(box[1]!), height = double.parse(box[2]!), crop = recipe.crop;
  final frame = PictureFrame(
    crop[0] * width,
    crop[1] * height,
    crop[2] * width,
    crop[3] * height,
    without: recipe.without,
  );
  final lines = readLines(svg, frame);
  if (args.contains('--styles')) {
    final sums = <String, (int, double)>{};
    for (final l in lines) {
      final (n, d) = sums[l.style] ?? (0, 0.0);
      sums[l.style] = (n + 1, d + l.length);
    }
    for (final e in sums.entries.toList()..sort((a, b) => b.value.$2.compareTo(a.value.$2))) {
      stdout.writeln('${e.key}  ${e.value.$1} lines, ${e.value.$2.toStringAsFixed(2)} widths');
    }
    return;
  }
  final pairing =
      Pairing(
          recipe,
          map,
          lines,
          readLabels(File(labelFile).readAsStringSync(), frame),
          frame.ratio,
          blind: args.contains('--blind'),
        )
        ..pairLifts()
        ..pairPistes();
  File(out).writeAsStringSync(jsonEncode(pairing.panorama.toJson()));
  final lifts = pairing.lifts.where((l) => pairing.found.containsKey(l.id)).length;
  final pistes = pairing.pistes.where((l) => pairing.found.containsKey(l.id)).length;
  double km(Iterable<Piste> p) => p.fold(0.0, (a, b) => a + lineLengthM(b.line)) / 1000;
  stdout
    ..writeln(
      '$lifts of ${pairing.lifts.length} lifts, $pistes of ${pairing.pistes.length} pistes '
      '(${km(pairing.pistes.where((l) => pairing.found.containsKey(l.id))).toStringAsFixed(1)} of ${km(pairing.pistes).toStringAsFixed(1)} km)',
    )
    ..writeln(pairing.notes.join('\n'))
    ..writeln(
      'without a line: ${[for (final p in pairing.pistes)
        if (!pairing.found.containsKey(p.id)) '${p.ref ?? p.name ?? p.id}(${lineLengthM(p.line).round()} m, ${pairing.scores[p.id]?.toStringAsFixed(1)})'].join(', ')}',
    );
  final (right, all) = pairing.atTheirNames;
  stdout.writeln('names: $right of $all pistes lie at their name or number');
  final taps = pairing.tapsOnNumbers;
  stdout.writeln(
    'taps on printed numbers: ${taps.right} right, ${taps.wrong.length - taps.none} wrong, ${taps.none} on nothing',
  );
  File('$out.taps').writeAsStringSync(taps.wrong.join('\n'));
  File('$out.left').writeAsStringSync(
    jsonEncode({
      for (final l in pairing.left.values)
        l.id: [
          for (final m in l.marks) ...[
            (m.t * 1000).round(),
            (m.at.x * 1e4).round(),
            (m.at.y * 1e4).round(),
          ],
        ],
    }),
  );
  stdout.writeln('named: ${pairing.named} lifts');
  final quality = Quality.of(PanoramaPlacer(pairing.panorama, map));
  File('$out.far').writeAsStringSync(
    [for (final f in quality.far) '${f.id} ${f.t.toStringAsFixed(2)} ${f.off.toStringAsFixed(4)}']
        .join('\n'),
  );
  stdout
    ..writeln(quality)
    ..writeln(quality.badJoins.take(40).join(', '));
}
