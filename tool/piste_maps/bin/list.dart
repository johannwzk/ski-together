import 'dart:convert';
import 'dart:io';

import 'package:ski_core/ski_core.dart';

/// Writes index.json, which tells the app where there is a piste map, next to the others.
/// Arguments: folder of map cells, folder of piste maps.
void main(List<String> args) {
  final [cells, maps] = args;
  Map<String, Object?> read(File f) => jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
  List<File> jsonIn(String dir) => [
    for (final f in Directory(dir).listSync().whereType<File>())
      if (f.path.endsWith('.json') && !f.path.endsWith('index.json')) f,
  ]..sort((a, b) => a.path.compareTo(b.path));
  final map = mergeSkiMaps([for (final f in jsonIn(cells)) decodeSkiMap(read(f))]);
  final list = [for (final f in jsonIn(maps)) PanoramaEntry.of(Panorama.fromJson(read(f)), map)];
  File('$maps/index.json').writeAsStringSync('${jsonEncode(encodePanoramaList(list))}\n');
}
