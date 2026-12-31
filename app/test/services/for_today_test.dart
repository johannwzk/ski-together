import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/group/for_today.dart';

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
}
