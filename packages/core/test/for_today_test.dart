import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

void main() {
  DateTime on(int day, int hour, [int minute = 0]) => DateTime(2027, 1, day, hour, minute);

  test('what was set during the day ends with the day', () {
    expect(isForToday(on(5, 11), on(5, 11)), isTrue);
    expect(isForToday(on(5, 11), on(5, 23, 59)), isTrue);
    expect(isForToday(on(5, 11), on(6, 0)), isFalse);
    expect(isForToday(on(5, 16, 59), on(6, 8)), isFalse);
    expect(isForToday(on(5, 11).toUtc(), on(6, 8)), isFalse);
  });

  test('a plan made in the evening is for the next morning too', () {
    expect(isForToday(on(5, 20), on(6, 8)), isTrue);
    expect(isForToday(on(5, 20).toUtc(), on(6, 8)), isTrue);
    expect(isForToday(on(5, 17), on(6, 10, 59)), isTrue);
    expect(isForToday(on(5, 20), on(6, 14)), isFalse);
  });

  test('what begins later counts from now on', () {
    expect(isForToday(on(6, 9), on(5, 20)), isTrue);
  });

  test('yesterday’s meeting point and route are over', () {
    GroupState group({DateTime? at, DateTime? startAt}) => GroupState(
      id: 'g',
      name: 'Crew',
      inviteCode: 'code',
      expiresAt: on(9, 0),
      members: const [],
      meet: MeetPoint(lat: 47, lon: 10, label: 'Hut', byMemberId: 'a', setAt: on(5, 11), at: at),
      route: SharedRoute(
        name: 'Round',
        stops: const [],
        byMemberId: 'a',
        setAt: on(5, 11),
        startAt: startAt,
      ),
    );
    expect(group().meetToday(on(5, 15))?.label, 'Hut');
    expect(group().routeToday(on(5, 15))?.name, 'Round');
    expect(group().meetToday(on(6, 8)), isNull);
    expect(group().routeToday(on(6, 8)), isNull);
    expect(group(at: on(6, 12)).meetToday(on(6, 8))?.label, 'Hut');
    expect(group(startAt: on(6, 9)).routeToday(on(6, 8))?.name, 'Round');
  });
}
