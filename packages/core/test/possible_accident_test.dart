import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

final _now = DateTime.utc(2027, 1, 2, 11);

void main() {
  Member member(
    String id, {
    double m = 0,
    double speed = 0,
    bool accident = false,
    HelpCall? help,
    int minutesAgo = 0,
  }) => Member(
    id: id,
    name: id,
    color: 1,
    help: help,
    position: LivePosition(
      lat: 47 + m / 111195,
      lon: 10,
      speed: speed,
      time: _now.subtract(Duration(minutes: minutesAgo)),
      possibleAccident: accident,
    ),
  );

  final fallen = member('Lena', accident: true);

  bool shown(Member member, List<Member> others, {MeetPoint? meet}) => GroupState(
    id: 'g',
    name: 'Crew',
    inviteCode: 'c',
    expiresAt: _now,
    members: [member, ...others],
    meet: meet,
  ).possibleAccident(member);

  test('somebody alone who does not move', () {
    expect(shown(fallen, [member('Jonas', m: 800)]), isTrue);
    expect(shown(member('Lena'), []), isFalse);
  });

  test('not while somebody stands with them, but somebody skiing past changes nothing', () {
    expect(shown(fallen, [member('Jonas', m: 30)]), isFalse);
    expect(shown(fallen, [member('Jonas', m: 30, speed: 9)]), isTrue);
    // They were there long before.
    expect(shown(fallen, [member('Jonas', m: 30, minutesAgo: 20)]), isTrue);
  });

  test('not at the meeting point', () {
    final meet = MeetPoint(lat: 47, lon: 10, label: 'Here', byMemberId: 'Jonas', setAt: _now);
    expect(shown(fallen, [], meet: meet), isFalse);
  });

  test('a call for help says more', () {
    expect(
      shown(
        member(
          'Lena',
          accident: true,
          help: HelpCall(id: 'h', at: _now),
        ),
        [],
      ),
      isFalse,
    );
  });

  test('older apps do not send it, and only a true one is sent', () {
    expect(fallen.position!.toJson()['possibleAccident'], isTrue);
    final json = member('Lena').position!.toJson();
    expect(json.containsKey('possibleAccident'), isFalse);
    expect(LivePosition.fromJson(json).possibleAccident, isFalse);
  });
}
