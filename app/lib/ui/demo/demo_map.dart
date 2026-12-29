import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import 'see_map.dart';

const seeArea = SkiArea(id: 'see', name: 'See', center: GeoPoint(47.0745, 10.4900), country: 'AT');

/// The real lifts and pistes of See in Austria.
final SkiMap demoSkiMap = _parse(jsonDecode(seeMapJson) as Map<String, Object?>);

SkiMap _parse(Map<String, Object?> json) {
  List<Map<String, Object?>> list(String key) => [
    for (final e in json[key]! as List) (e as Map).cast<String, Object?>(),
  ];
  List<GeoPoint> line(Object? flat) {
    final v = [for (final n in flat! as List) (n as num).toDouble()];
    return [for (var i = 0; i + 2 < v.length; i += 3) GeoPoint(v[i], v[i + 1], v[i + 2])];
  }

  return SkiMap(
    areas: const [seeArea],
    lifts: [
      for (final l in list('lifts'))
        Lift(
          id: l['id']! as String,
          type: LiftType.parse(l['t'] as String?),
          line: line(l['l']),
          name: l['n'] as String?,
          durationS: l['s'] as int?,
          occupancy: l['o'] as int?,
          capacityPerHour: l['c'] as int?,
        ),
    ],
    pistes: [
      for (final p in list('pistes'))
        Piste(
          id: p['id']! as String,
          difficulty: Difficulty.parse(p['d'] as String?),
          line: line(p['l']),
          name: p['n'] as String?,
          ref: p['r'] as String?,
          grooming: p['g'] as String?,
          profile: [for (final e in (p['p'] ?? const []) as List) (e as num).toDouble()],
        ),
    ],
    places: _seePlaces,
  );
}

const _seePlaces = [
  SkiPlace(
    id: 'w137423171',
    kind: PlaceKind.restaurant,
    point: GeoPoint(47.07375, 10.47709, 1796),
    name: 'Panoramarestaurant Medrigalm',
  ),
  SkiPlace(
    id: 'n9377111629',
    kind: PlaceKind.hut,
    point: GeoPoint(47.07904, 10.49532, 1940),
    name: 'Versingalpe',
  ),
  SkiPlace(
    id: 'w51844516',
    kind: PlaceKind.restaurant,
    point: GeoPoint(47.06972, 10.4924, 2300),
    name: 'Gratli',
  ),
  SkiPlace(
    id: 'w155094206',
    kind: PlaceKind.hut,
    point: GeoPoint(47.06573, 10.50482, 2256),
    name: 'Ascher Hütte',
  ),
  SkiPlace(id: 'n2797700205', kind: PlaceKind.toilets, point: GeoPoint(47.06971, 10.49235, 2300)),
];

/// Seconds a ride takes in the demo.
int demoRideSeconds(Lift lift) {
  if (lift.durationS case final s?) return s;
  final speed = switch (lift.type) {
    LiftType.gondola || LiftType.cableCar => 5.0,
    LiftType.chairLift => 4.2,
    LiftType.magicCarpet => 0.8,
    _ => 2.6,
  };
  return (lineLengthM(lift.line) / speed).round() + 25;
}

class DemoMapData implements MapDataController {
  @override
  final view = ValueNotifier(MapDataView(status: MapDataStatus.ready, map: demoSkiMap));

  @override
  Future<void> ensureAround(GeoPoint center) async {}

  @override
  Future<List<SkiArea>> searchAreas(String query) async =>
      seeArea.name.toLowerCase().contains(query.toLowerCase()) ? [seeArea] : const [];

  @override
  LiftEstimate liftEstimate(Lift lift) {
    final seconds = demoRideSeconds(lift);
    return switch (lift.type) {
      LiftType.gondola => LiftEstimate(
        seconds: seconds,
        source: LiftEstimateSource.mine,
        samples: 4,
      ),
      LiftType.chairLift => LiftEstimate(
        seconds: seconds,
        source: LiftEstimateSource.group,
        samples: 11,
      ),
      _ => LiftEstimate(seconds: seconds, source: LiftEstimateSource.guess),
    };
  }
}
