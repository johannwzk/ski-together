import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/bootstrap.dart';
import 'package:skitogether/data/database.dart';

/// The app without its screens, for ski_times.py, which leaves the ski times to
/// set in a file next to the database.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final services = await createServices();
  final order = File('${File(await AppDb.defaultPath()).parent.path}/order.json');
  if (order.existsSync()) {
    final {'from': from as int, 'to': to as int} =
        jsonDecode(order.readAsStringSync()) as Map<String, Object?>;
    order.deleteSync();
    await services.skiTimes!.save(
      SkiTimes(from: from, to: to, lastDay: DateTime.now().add(const Duration(days: 6))),
    );
  }
  final live = services.recorder.live;
  runApp(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: ValueListenableBuilder(
          valueListenable: live,
          builder: (_, live, _) => Text('${live.status.name} ${live.pointCount} points'),
        ),
      ),
    ),
  );
}
