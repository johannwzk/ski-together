import 'dart:io';

import 'package:map_data/build.dart';

Future<void> main(List<String> args) async {
  if (args.length != 2) {
    stderr.writeln('Usage: dart run bin/build_map.dart <folder with *.geojson> <output folder>');
    exit(64);
  }
  final report = await buildMapData(Directory(args[0]), Directory(args[1]));
  print(report);
  // The source announces that its format may change. Better keep last week's
  // files online than replace them with a nearly empty map.
  if (report.areas < 3000 || report.lifts < 20000 || report.pistes < 80000) {
    stderr.writeln('Far fewer features than expected, refusing this result.');
    exit(1);
  }
}
