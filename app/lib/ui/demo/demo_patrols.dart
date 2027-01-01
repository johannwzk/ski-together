import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';

/// The ski patrol of See, where the demo is. Its number is the real one, in case somebody
/// calls it from here after all.
class DemoPatrols implements PatrolController {
  @override
  final ValueNotifier<SkiPatrolList> known = ValueNotifier(
    SkiPatrolList(
      patrols: [
        SkiPatrol(
          id: 'See',
          name: 'See',
          number: '+43 5441 8288 22',
          areas: const ['r4017822'],
          points: const [GeoPoint(47.083, 10.465), GeoPoint(47.06, 10.49), GeoPoint(47.05, 10.5)],
          source: 'https://www.kappl-see.com/en/plan-your-trip/service-contact',
          seen: DateTime(2027),
        ),
      ],
    ),
  );

  @override
  final ValueNotifier<List<SkiPatrol>> own = ValueNotifier(const []);

  @override
  Future<void> refresh() async {}

  @override
  void save(SkiPatrol patrol) => own.value = [
    patrol,
    for (final p in own.value)
      if (p.id != patrol.id) p,
  ];

  @override
  void remove(String id) => own.value = [
    for (final p in own.value)
      if (p.id != id) p,
  ];
}
