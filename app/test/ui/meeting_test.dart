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

const _at = GeoPoint(47.002, 10, 1050);

Activity _riding({required int minutes}) => Activity(
  kind: ActivityKind.lift,
  featureId: _gondola.id,
  since: demoNow.subtract(Duration(minutes: minutes)),
);

Member _friend(
  String id, {
  Activity? activity,
  Duration age = Duration.zero,
  bool away = false,
  bool paused = false,
}) => Member(
  id: id,
  name: id,
  color: 0,
  paused: paused,
  awaySince: away ? demoNow : null,
  position: LivePosition(
    lat: _at.lat,
    lon: _at.lon,
    time: demoNow.subtract(age),
    activity: activity,
  ),
);

/// I ride the gondola down together with [friends]. My position is [age] old.
AppServices _services(List<Member> friends, {Duration age = Duration.zero}) {
  final world = DemoWorld(now: demoNow, running: false);
  return AppServices(
    recorder: _Recorder(
      LiveSnapshot(
        status: RecorderStatus.recording,
        last: TrackPoint(time: demoNow.subtract(age), lat: _at.lat, lon: _at.lon),
        activity: _riding(minutes: 9),
      ),
    ),
    sessions: world.sessions,
    group: _Group(friends),
    mapData: _MapData(),
    settings: world.settings,
    routes: world.services.routes,
  );
}

void main() {
  setUpUi();

  test('who rides a gondola down gets off at the bottom', () async {
    final meeting = Meeting.of(
      _services([
        _friend('down', activity: _riding(minutes: 9)),
        _friend('up', activity: _riding(minutes: 1)),
      ]),
      _at,
    );
    final times = await meeting.arrivals(_gondola.bottom);
    expect(times.seconds['me'], closeTo(60, 30));
    expect(times.seconds['down'], closeTo(60, 30));
    expect(times.seconds['up'], greaterThan(600));
    expect((await meeting.myTimes([_gondola.bottom])).values.single, times.seconds['me']);
  });

  test('nobody waits for who sits out or was last seen long ago', () {
    final services = _services([
      _friend('here'),
      _friend('old', age: const Duration(minutes: 10)),
      _friend('hidden', paused: true),
      _friend('away', away: true),
    ]);
    Iterable<String> found({required bool withAway}) {
      final meeting = Meeting.of(services, _at, withAway: withAway);
      return ['me', 'here', 'old', 'hidden', 'away'].where(meeting.includes);
    }

    expect(found(withAway: false), ['me', 'here']);
    expect(found(withAway: true), ['me', 'here', 'away']);
  });

  test('nor for me where I was long ago', () {
    bool withMe(Duration age) =>
        Meeting.of(_services([_friend('here')], age: age), _at).includes('me');
    expect(withMe(const Duration(minutes: 2)), isTrue);
    expect(withMe(const Duration(minutes: 4)), isFalse);
  });
}
