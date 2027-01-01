import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/recording/recording_notice.dart';
import 'package:skitogether/ui/language.dart';
import 'package:ski_core/ski_core.dart';

import 'helpers.dart';

/// A chairlift of 1500 m that takes 5 minutes.
void main() {
  tearDown(() => language = Language.en);

  const top = 45 + 1500 / 111195;
  const line = [GeoPoint(45, 1, 1500), GeoPoint(top, 1, 1900)];
  Lift lift({String? name = 'Gratli', bool twoWay = false}) => Lift(
    id: 'lift',
    type: LiftType.chairLift,
    line: line,
    name: name,
    twoWay: twoWay,
    areaIds: const [],
  );
  const day = TrackStats(runCount: 3, skiDistanceM: 12340, descentM: 2100, maxSpeed: 20);

  late RecordingNotice notice;
  late SkiMap map;
  setUp(() {
    notice = RecordingNotice();
    map = SkiMap(areas: const [], lifts: [lift()], pistes: const []);
  });

  /// [seconds] after boarding, [part] of the way up.
  (String, String) look(
    int seconds,
    double part, {
    ActivityKind kind = ActivityKind.lift,
    String? id = 'lift',
    TrackStats stats = day,
    bool down = false,
  }) => notice.look(
    LiveSnapshot(
      status: RecorderStatus.recording,
      last: TrackPoint(
        time: t0.add(Duration(seconds: seconds)),
        lat: 45 + part * 1500 / 111195,
        lon: 1,
      ),
      stats: stats,
      activity: Activity(
        kind: kind,
        featureId: kind == ActivityKind.lift ? id : null,
        since: t0,
        down: down,
      ),
    ),
    map: map,
    rideSeconds: (_) => 300,
    units: Units.metric,
  );

  test('counts the minutes to the top, and says nothing else but the lift', () {
    expect(look(15, 0.05), ('~5 min to the top', 'Gratli'));
    final titles = [for (var s = 30; s <= 300; s += 15) look(s, s / 300).$1];
    expect(titles.toSet(), [
      '~5 min to the top',
      '~4 min to the top',
      '~3 min to the top',
      '~2 min to the top',
      'Almost there',
    ]);
    language = Language.de;
    expect(look(300, 1).$1, 'Gleich oben');
  });

  test('never goes back up by a minute, only when it was wrong by more', () {
    expect(look(60, 0.21).$1, startsWith('~4'));
    expect(look(75, 0.19).$1, startsWith('~4'));
    expect(look(90, 0.05).$1, startsWith('~4'));
    expect(look(105, 0.5).$1, startsWith('~3'));
    expect(look(120, 0.05).$1, startsWith('~5'));
  });

  test('stands still when the lift does, and goes on with it', () {
    expect(look(120, 0.41).$1, startsWith('~3'));
    for (var s = 135; s < 600; s += 15) {
      expect(look(s, 0.41, kind: ActivityKind.rest), ('~3 min to the top', 'Gratli'));
    }
    expect(look(660, 0.61).$1, startsWith('~2'));
  });

  test('is about the day again at the top, on skis or after a long rest', () {
    const numbers = ('Recording', '12.3\u00A0km · max 72\u00A0km/h');
    look(270, 0.9);
    // The recorder still sees a lift, but no longer which.
    expect(look(310, 1, id: null).$1, 'Almost there');
    expect(look(330, 1, kind: ActivityKind.rest), numbers);
    look(1000, 0.5);
    expect(look(1015, 0.5, kind: ActivityKind.run), numbers);
    look(2000, 0.5);
    expect(look(2700, 0.5, kind: ActivityKind.rest), numbers);
  });

  test('stays with the lift where that dips like a run', () {
    look(120, 0.4);
    expect(look(135, 0.45, kind: ActivityKind.run).$1, startsWith('~3'));
    expect(look(150, 0.5, kind: ActivityKind.run).$1, startsWith('~3'));
    expect(look(165, 0.45, kind: ActivityKind.run).$1, 'Recording');
  });

  test('invents no time', () {
    expect(look(20, 0.05, id: null), ('On a lift', ''));
    map = SkiMap(areas: const [], lifts: [lift(twoWay: true)], pistes: const []);
    expect(look(200, 0.35), ('On Gratli', ''), reason: 'rides down');
  });

  test('counts nothing on the way down, also while the lift stands still', () {
    expect(look(20, 0.95, down: true), ('On Gratli', ''));
    expect(look(60, 0.8, down: true), ('On Gratli', ''));
    expect(look(120, 0.8, kind: ActivityKind.rest), ('On Gratli', ''));
  });

  test('names a lift without a name by its type', () {
    map = SkiMap(areas: const [], lifts: [lift(name: null)], pistes: const []);
    expect(look(20, 0.05).$2, 'Chairlift');
  });

  test('says nothing about the day before there is something to say', () {
    expect(look(0, 0, kind: ActivityKind.rest, stats: const TrackStats()), ('Recording', ''));
    language = Language.de;
    expect(dayNumbers(day, Units.metric), '12,3\u00A0km · max. 72\u00A0km/h');
  });
}
