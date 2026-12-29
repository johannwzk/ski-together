import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/bootstrap.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/ui/language.dart';

/// The app without its screens, for ski_times.py, which leaves the ski times to
/// set in a file next to the database.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final services = await createServices();
  final order = File('${File(await AppDb.defaultPath()).parent.path}/order.json');
  Timer.periodic(const Duration(seconds: 1), (_) => _obey(order, services));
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

Future<void> _obey(File order, AppServices services) async {
  if (!order.existsSync()) return;
  final {
    'from': from as int,
    'to': to as int,
    'days': days as List,
    'skip': skip as bool,
  } = jsonDecode(order.readAsStringSync()) as Map<String, Object?>;
  order.deleteSync();
  // The notices come from a recorder that Android started, or from no Dart at all.
  await services.settings.update(services.settings.settings.value.copyWith(language: 'de'));
  language = Language.de;
  await services.skiTimes!.save(
    SkiTimes(
      from: from,
      to: to,
      days: days.cast<int>().toSet(),
      lastDay: DateTime.now().add(const Duration(days: 6)),
    ),
  );
  await services.skiTimes!.skipToday(skip);
}
