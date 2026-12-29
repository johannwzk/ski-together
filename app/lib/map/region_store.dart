import 'dart:async';

import 'package:maplibre_gl/maplibre_gl.dart';

import '../app_api.dart';
import 'map_server.dart';
import 'offline_area.dart';

/// MapLibre's own offline storage; tests use another.
abstract class RegionStore {
  /// Downloads everything [styleFile] needs for [area]. The stream gives the
  /// share that is there and the bytes so far, and ends once all of it is.
  Stream<(double, int)> download(OfflineArea area, String styleFile, void Function(int id) onId);

  Future<int> sizeOf(int id);

  /// Deletes every region but [id].
  Future<void> deleteAllBut(int? id);
}

class MapLibreRegions implements RegionStore {
  /// The most the tile server's terms allow for one download.
  static const _maxTiles = 3000;

  @override
  Stream<(double, int)> download(OfflineArea area, String styleFile, void Function(int id) onId) {
    late final StreamController<(double, int)> out;
    Future<void> start() async {
      try {
        await setOfflineTileCountLimit(_maxTiles);
        // Everything else stays at MapLibre's defaults, as the terms ask.
        final region = await downloadOfflineRegion(
          OfflineRegionDefinition(
            bounds: LatLngBounds(
              southwest: LatLng(area.southWest.lat, area.southWest.lon),
              northeast: LatLng(area.northEast.lat, area.northEast.lon),
            ),
            mapStyleUrl: Uri.file(styleFile).toString(),
            minZoom: offlineMinZoom.toDouble(),
            maxZoom: mapTilesMaxZoom.toDouble(),
          ),
          onEvent: (event) {
            if (out.isClosed) return;
            switch (event) {
              case InProgress():
                out.add((event.progress / 100, event.completedResourceSize));
              case Success():
                unawaited(out.close());
              case Error():
                out.addError(event.cause);
                unawaited(out.close());
            }
          },
        );
        onId(region.id);
      } catch (e) {
        if (out.isClosed) return;
        out.addError(e);
        unawaited(out.close());
      }
    }

    out = StreamController(onListen: () => unawaited(start()));
    return out.stream;
  }

  @override
  Future<int> sizeOf(int id) async => (await getOfflineRegionStatus(id)).completedResourceSize;

  @override
  Future<void> deleteAllBut(int? id) async {
    for (final region in await getListOfRegions()) {
      if (region.id != id) await deleteOfflineRegion(region.id);
    }
  }
}
