import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/demo/demo_services.dart' show DemoWorld;
import 'package:skitogether/ui/together/meeting.dart';

import 'harness.dart';

const _gondola = Lift(
  id: 'g',
  type: LiftType.gondola,
  line: [GeoPoint(47, 10, 1000), GeoPoint(47.02, 10, 1500)],
  twoWay: true,
);

/// A map of one gondola that takes ten minutes.
class _MapData extends Fake implements MapDataController {
  @override
  final view = ValueNotifier(
    MapDataView(
      status: MapDataStatus.ready,
      map: SkiMap(areas: const [], lifts: const [_gondola], pistes: const []),
    ),
  );

  @override
  LiftEstimate liftEstimate(Lift lift) =>
      const LiftEstimate(seconds: 600, source: LiftEstimateSource.guess);
}

class _Recorder extends Fake implements RecorderController {
  _Recorder(LiveSnapshot now) : live = ValueNotifier(now);

  @override
  final ValueNotifier<LiveSnapshot> live;
}

class _Group extends Fake implements GroupController {
  _Group(List<Member> members)
    : view = ValueNotifier(
        GroupView(
          link: GroupLink.online,
          myId: 'me',
          group: GroupState(
            id: 'x',
            name: 'x',
            inviteCode: 'x',
            expiresAt: demoNow,
            members: members,
          ),
        ),
      );

  @override
  final ValueNotifier<GroupView> view;
}

void main() {
  setUpUi();

  test('who rides a gondola down gets off at the bottom', () async {
    const at = GeoPoint(47.002, 10, 1050);
    Activity riding({required int minutes}) => Activity(
      kind: ActivityKind.lift,
      featureId: _gondola.id,
      since: demoNow.subtract(Duration(minutes: minutes)),
    );
    Member friend(String id, {required int minutes}) => Member(
      id: id,
      name: id,
      color: 0,
      position: LivePosition(
        lat: at.lat,
        lon: at.lon,
        time: demoNow,
        activity: riding(minutes: minutes),
      ),
    );
    final world = DemoWorld(now: demoNow, running: false);
    final services = AppServices(
      recorder: _Recorder(
        LiveSnapshot(
          status: RecorderStatus.recording,
          last: TrackPoint(time: demoNow, lat: at.lat, lon: at.lon),
          activity: riding(minutes: 9),
        ),
      ),
      sessions: world.sessions,
      group: _Group([friend('down', minutes: 9), friend('up', minutes: 1)]),
      mapData: _MapData(),
      settings: world.settings,
      routes: world.services.routes,
    );
    final times = await Meeting.of(services, at).arrivals(_gondola.bottom);
    expect(times['me'], closeTo(60, 30));
    expect(times['down'], closeTo(60, 30));
    expect(times['up'], greaterThan(600));
    expect((await Meeting.of(services, at).myTimes([_gondola.bottom])).values.single, times['me']);
  });
}
