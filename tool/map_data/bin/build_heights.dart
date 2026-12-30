import 'dart:io';

import 'package:map_data/heights.dart';

Future<void> main(List<String> args) async {
  final minutes = args.length == 2 ? int.tryParse(args[1]) : null;
  if (minutes == null) {
    stderr.writeln('Usage: dart run bin/build_heights.dart <output of build_map> <minutes>');
    exit(64);
  }
  print(await buildHeights(Directory(args[0]), limit: Duration(minutes: minutes)));
}
