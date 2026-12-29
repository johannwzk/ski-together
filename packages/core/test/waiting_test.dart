import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_map.dart';

Segment _segment(SegmentKind kind, int minutes) => Segment(
  kind: kind,
  startIndex: 0,
  endIndex: 1,
  start: DateTime.utc(2026, 1, 1, 9),
  end: DateTime.utc(2026, 1, 1, 9, minutes),
  distanceM: 0,
  ascentM: 0,
  descentM: 0,
);

void main() {
  final short = _segment(SegmentKind.rest, 3), long = _segment(SegmentKind.rest, 12);
  final run = _segment(SegmentKind.run, 4), ride = _segment(SegmentKind.lift, 6);

  test('a short stop before a lift is waiting', () {
    expect(isWait([run, short, ride], 1), isTrue);
    expect(isWait([run, long, ride], 1), isFalse);
    expect(isWait([run, short, run], 1), isFalse);
    expect(isWait([run, short, ride], 2), isFalse);
  });

  test('while standing there, a lift that starts here decides', () {
    final map = mapOf(
      lifts: [
        lift('l', [at(0, 0), at(0, 1000)]),
      ],
    );
    expect(isWait([run, short], 1, here: at(30, 10), map: map), isTrue);
    expect(isWait([run, short], 1, here: at(0, 1000), map: map), isFalse);
    expect(isWait([run, long], 1, here: at(30, 10), map: map), isFalse);
    expect(isWait([run, short], 1), isFalse);
  });
}
