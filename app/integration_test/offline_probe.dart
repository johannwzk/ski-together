import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/bootstrap.dart';
import 'package:skitogether/map/offline_area.dart';
import 'package:skitogether/ui/app.dart';

Future<void> main() async {
  final s = await createServices();
  runApp(SkiApp(services: s));
  if (s.offlineMap.view.value.kept != null) return;
  Future<void> measure(OfflineArea a) async {
    final begin = DateTime.now();
    print('OFFLINE start ${a.name} ${offlineTileCount(a.southWest, a.northEast)} tiles, '
        'estimate ${a.megabytes} MB, ${a.southWest.lat},${a.southWest.lon} ${a.northEast.lat},${a.northEast.lon}');
    await s.offlineMap.keep(a);
    final v = s.offlineMap.view.value;
    print('OFFLINE ${v.failed == null ? 'kept' : 'FAILED'} ${v.kept?.name} ${v.kept?.megabytes} MB '
        'after ${DateTime.now().difference(begin).inSeconds} s');
  }

  const large = GeoPoint(45.33, 6.6);
  if (const bool.fromEnvironment('LARGE')) {
    await s.mapData.ensureAround(large);
    final a = offlineAreaAt(s.mapData.view.value.map, large);
    if (a != null) await measure(a);
  }
  Timer.periodic(const Duration(seconds: 5), (t) async {
    if (s.recorder.live.value.last == null) return;
    final v = s.offlineMap.view.value;
    print('OFFLINE state here=${v.here?.name} offer=${v.offer}');
    if (!v.offer) return;
    t.cancel();
    await measure(v.here!);
    print('OFFLINE done');
  });
}
