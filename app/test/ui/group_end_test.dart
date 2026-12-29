import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/clock.dart';
import 'package:skitogether/ui/format.dart';
import 'package:skitogether/ui/together/create_group_sheet.dart';

/// 2026-12-29 is a Tuesday.
void main() {
  const fmt = Fmt(Units.metric);
  tearDown(() => uiNow = DateTime.now);
  void at(int day, int hour) => uiNow = () => DateTime(2026, 12, day, hour);

  test('a day counts from today in the morning and from tomorrow in the evening', () {
    at(29, 9);
    expect(groupEnd(1), DateTime(2026, 12, 30, 4));
    expect(groupEnd(3), DateTime(2027, 1, 1, 4));
    at(29, 22);
    expect(groupEnd(1), DateTime(2026, 12, 31, 4));
    expect(groupEnd(3), DateTime(2027, 1, 2, 4));
    at(30, 1);
    expect(groupEnd(1), DateTime(2026, 12, 31, 4));
  });

  test('the end is told as a night', () {
    at(29, 9);
    expect(fmt.lastNight(groupEnd(1)), 'tonight');
    expect(fmt.lastNight(groupEnd(2)), 'tomorrow night');
    expect(fmt.lastNight(groupEnd(7)), 'Monday night');
    at(29, 22);
    expect(fmt.lastNight(groupEnd(1)), 'tomorrow night');
    expect(fmt.lastNight(groupEnd(7)), 'Tue, 5 January 2027');
    // Still the evening of the last day.
    at(30, 1);
    expect(fmt.lastNight(DateTime(2026, 12, 30, 4)), 'tonight');
  });
}
