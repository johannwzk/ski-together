import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';

const _see = OfflineArea(
  id: 'see',
  name: 'See',
  megabytes: 31,
  southWest: GeoPoint(47.04, 10.43),
  northEast: GeoPoint(47.11, 10.55),
);

/// Downloads nothing, but looks like it.
class DemoOfflineMap implements OfflineMapController {
  @override
  final ValueNotifier<OfflineMapView> view = ValueNotifier(const OfflineMapView(here: _see));

  /// What the next screens should show.
  void offer() => view.value = const OfflineMapView(here: _see, offer: true);
  void load(double progress) => view.value = OfflineMapView(
    here: _see,
    loading: _see,
    progress: progress,
    kept: view.value.kept,
    keptAt: view.value.keptAt,
  );
  void fail({bool storageFull = false}) => view.value = OfflineMapView(
    here: _see,
    failed: _see,
    storageFull: storageFull,
    kept: view.value.kept,
    keptAt: view.value.keptAt,
  );

  @override
  void located(GeoPoint at) {}

  @override
  Future<void> keep(OfflineArea area) async {
    for (var done = 0; done < 20; done++) {
      load(done / 20);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (view.value.loading == null) return;
    }
    view.value = OfflineMapView(here: _see, kept: _see, keptAt: uiNow());
  }

  @override
  void dismissOffer() =>
      view.value = OfflineMapView(here: _see, kept: view.value.kept, keptAt: view.value.keptAt);

  @override
  Future<void> remove() async => view.value = view.value.loading == null
      ? const OfflineMapView(here: _see)
      : OfflineMapView(here: _see, kept: view.value.kept, keptAt: view.value.keptAt);
}
