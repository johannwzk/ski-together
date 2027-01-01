import 'package:ski_core/ski_core.dart';
import 'package:ski_together_server/src/groups.dart';
import 'package:ski_together_server/src/texts.dart';
import 'package:test/test.dart';

import '../web/scene.dart';
import '../web/status.dart';

void main() {
  const en = Texts('en'), de = Texts('de'), it = Texts('it');
  final now = DateTime.utc(2027, 1, 5, 11);
  const bottom = GeoPoint(47, 10.5), top = GeoPoint(47.01, 10.5);
  final map = SkiMap(
    areas: const [],
    lifts: [
      Lift(id: 'l', type: LiftType.values.first, line: [bottom, top], name: 'Sunny'),
    ],
    pistes: [
      Piste(id: 'p', difficulty: Difficulty.easy, line: [top, bottom], ref: '11'),
    ],
  );

  Member member(
    String name, {
    int ago = 0,
    Activity? activity,
    GeoPoint at = const GeoPoint(47.008, 10.5),
    bool paused = false,
    DateTime? awaySince,
    HelpCall? help,
    GroupMessage? message,
    bool follower = false,
  }) => Member(
    id: name,
    name: name,
    color: 0x1E88E5,
    paused: paused,
    awaySince: awaySince,
    help: help,
    message: message,
    follower: follower,
    position: paused || follower
        ? null
        : LivePosition(
            lat: at.lat,
            lon: at.lon,
            time: now.subtract(Duration(seconds: ago)),
            speed: 8,
            activity: activity,
          ),
  );

  const run = Activity(kind: ActivityKind.run, featureId: 'p', featureName: 'Piste 11');

  test('says what somebody does and when they arrive', () {
    final josh = viewOf(en, member('Josh', activity: run), map, now);
    expect(josh.status, matches(r'^Skiing piste 11, bottom in ~\d+\u00a0min$'));
    expect(josh.note, isNull);
    expect(josh.label, 'Josh');

    const lift = Activity(kind: ActivityKind.lift, featureId: 'l');
    final mia = viewOf(en, member('Mia', activity: lift, at: bottom), map, now);
    expect(mia.status, matches(r'^On Sunny, top in ~\d+\u00a0min$'));
  });

  test('says when a place is only estimated or old', () {
    final later = viewOf(en, member('Josh', activity: run, ago: 80), map, now);
    expect(later.note, 'Last seen 1\u00a0min ago, estimated');

    final old = viewOf(en, member('Ben', ago: 1500), map, now);
    expect(old.status, 'Last seen 25\u00a0min ago');
    expect(old.label, 'Ben, 25\u00a0min ago');
    expect(old.old, isTrue);
  });

  test('says it in the language of the page', () {
    final josh = member('Josh', activity: run);
    expect(viewOf(de, josh, map, now).status, matches(r'^Fährt Piste 11, unten in ~\d+\u00a0min$'));
    expect(viewOf(it, josh, map, now).status, matches(r'^Scia sulla pista 11, in fondo tra ~'));
    expect(viewOf(de, member('Ben', ago: 1500), map, now).label, 'Ben, vor 25\u00a0min');
  });

  test('works before the lifts and pistes are loaded', () {
    for (final (title, status) in [
      ('11', 'Fährt Piste 11'),
      ('Talabfahrt', 'Fährt Talabfahrt'),
      (null, 'Fährt abseits der Piste'),
    ]) {
      final skier = member(
        'Mia',
        activity: Activity(kind: ActivityKind.run, featureId: 'p', featureName: title),
      );
      expect(viewOf(de, skier, SkiMap.empty(), now).status, startsWith(status));
    }
    final view = viewOf(en, member('Josh', activity: run), SkiMap.empty(), now);
    expect(view.status, startsWith('Skiing piste 11'));
    expect(view.at, isNotNull);
  });

  test('puts those who sit out last and shows no place of those who hide', () {
    final away = member('Anna', awaySince: now);
    final hidden = member('Ben', paused: true);
    expect(viewOf(en, away, map, now).status, 'Sitting out since ${clock(now)}');
    expect(viewOf(en, away, map, now).at, isNotNull);
    expect(viewOf(en, hidden, map, now).status, 'Position hidden');
    expect(viewOf(en, hidden, map, now).at, isNull);
    final order = inOrder([away, hidden, member('Zoe'), member('Mia', ago: 900)], now);
    expect([for (final m in order) m.name], ['Zoe', 'Mia', 'Ben', 'Anna']);
  });

  HelpCall help(int ago, {GeoPoint? place}) => HelpCall(
    id: 'h',
    at: now.subtract(Duration(minutes: ago)),
    place: place,
    accuracy: place == null ? null : 12,
  );
  GroupMessage said(MessageKind kind, int ago) => GroupMessage(
    id: 'm',
    kind: kind,
    at: now.subtract(Duration(minutes: ago)),
  );

  test('a call for help comes before everything else, also of somebody who hides', () {
    final josh = member(
      'Josh',
      paused: true,
      awaySince: now,
      help: help(5, place: top),
    );
    final view = viewOf(en, josh, map, now);
    expect(view.status, 'Needs help, called 5\u00a0min ago');
    expect(
      view.note,
      'North 47.01000°, East 10.50000°, Accurate to 12\u00a0m, Last seen 5\u00a0min ago',
      reason: 'the place is as old as the call',
    );
    expect(view.at, top);
    expect(view.old, isFalse);
    expect(view.label, 'Josh needs help');
    expect(
      viewOf(de, josh, map, now).note,
      startsWith('Nord 47,01000°, Ost 10,50000°, Auf 12\u00a0m'),
    );
    expect(inOrder([member('Anna'), josh], now).first.name, 'Josh');

    final people = peopleSource([view, viewOf(en, member('Anna'), map, now)])['features']! as List;
    int order(Object? f) => ((f! as Map)['properties'] as Map)['order'] as int;
    expect(order(people.first), greaterThan(order(people.last)));
  });

  test('the place of a call for help is the newest that the phone has told', () {
    final moved = viewOf(
      en,
      member(
        'Josh',
        at: bottom,
        help: help(5, place: top),
      ),
      map,
      now,
    );
    expect(moved.at, bottom);
    expect(moved.note, 'North 47.00000°, East 10.50000°');
    final before = member(
      'Josh',
      at: bottom,
      ago: 600,
      help: help(5, place: top),
    );
    expect(viewOf(en, before, map, now).at, top);
    final unknown = viewOf(en, member('Josh', paused: true, help: help(5)), map, now);
    expect(unknown.at, isNull);
    expect(unknown.note, en.helpWhereUnknown);
  });

  test('nothing wrong with the map or with others hides a call for help', () {
    final josh = member(
      'Josh',
      at: bottom,
      help: help(5, place: top),
    );
    final anna = member('Anna', activity: run);
    final group = GroupState(
      id: 'g',
      name: 'Powder crew',
      inviteCode: 'ABC',
      expiresAt: now.add(const Duration(hours: 5)),
      members: [
        anna,
        josh,
        member('Own', help: help(1)),
      ],
    );
    expect(() => viewOf(en, anna, _BrokenMap(), now), throwsStateError);
    final called = callersIn(en, group, 'Own', now);
    expect([for (final f in called) f.member.name], ['Josh']);
    expect(called.single.at, bottom);

    final all = viewsOf(en, [anna, josh], _BrokenMap(), now);
    expect([for (final f in all) f.member.name], ['Josh', 'Anna']);
    expect(all.first.status, 'Needs help, called 5\u00a0min ago');
    expect(all.last.at, anna.position!.geo);
  });

  test('goes by the clock of the server', () {
    Duration gap(int serverAhead, [int known = 0]) =>
        clockGap(now.add(Duration(milliseconds: serverAhead)), now, Duration(milliseconds: known));
    expect(gap(15 * 60000), const Duration(minutes: 15), reason: 'the phone is slow');
    expect(gap(-3600000), const Duration(hours: -1), reason: 'the phone is fast');
    expect(gap(900300, 900000).inMilliseconds, 900000, reason: 'only a slower answer');
  });

  test('says that friends see somebody only while the server has their place', () {
    expect(placeLasts, GroupRegistry.followerPositionLifetime);
    expect(isSeen(member('Mia'), now), isTrue);
    expect(isSeen(member('Mia', ago: 601), now), isFalse);
    expect(isSeen(member('Mia', follower: true), now), isFalse, reason: 'no place');
    expect(isSeen(null, now), isFalse);
  });

  test('the mountain rescue is offered only to those who are where it answers', () {
    const austria = GeoPoint(47.2, 11.4), elsewhere = GeoPoint(46, 7.7);
    LivePosition at(GeoPoint place, {int ago = 0, double accuracy = 10}) => LivePosition(
      lat: place.lat,
      lon: place.lon,
      time: now.subtract(Duration(seconds: ago)),
      accuracy: accuracy,
    );
    List<String> numbers(LivePosition? own) => [for (final n in numbersFor(own, now)) n.number];
    expect(numbers(at(austria)), ['112', '140']);
    expect(numbers(at(elsewhere)), ['112']);
    expect(numbers(at(austria, ago: 900)), ['112']);
    expect(numbers(at(austria, accuracy: 20000)), ['112'], reason: 'only a guess');
    expect(numbers(null), ['112']);

    final josh = member('Josh', at: austria, help: help(1));
    expect(mayBeFar(at(const GeoPoint(47.21, 11.42)), [josh], now), isFalse);
    expect(mayBeFar(at(elsewhere), [josh], now), isTrue);
    expect(mayBeFar(null, [josh], now), isTrue);
    final unknown = member('Mia', paused: true, help: help(1));
    expect(mayBeFar(null, [unknown], now), isFalse, reason: 'no coordinates to give');
  });

  test('says who is on the way since the call', () {
    final josh = member('Josh', help: help(8), message: said(MessageKind.onMyWay, 1));
    final others = [
      josh,
      member('Anna', message: said(MessageKind.onMyWay, 2)),
      member('Mia', follower: true, message: said(MessageKind.onMyWay, 7)),
      member('Before', message: said(MessageKind.onMyWay, 9)),
      member('Other', message: said(MessageKind.waiting, 1)),
    ];
    expect([for (final m in comingTo(josh, others, now)) m.name], ['Anna', 'Mia']);
  });

  test('shows the last message as long as it counts, also of those in the browser', () {
    final waiting = member('Josh', message: said(MessageKind.waiting, 20));
    expect(viewOf(en, waiting, map, now).message?.kind, MessageKind.waiting);
    final over = member('Josh', message: said(MessageKind.waiting, 31));
    expect(viewOf(en, over, map, now).message, isNull);
    // Older servers keep all of them for half an hour.
    final gone = member('Josh', message: said(MessageKind.goingOn, 6));
    expect(viewOf(en, gone, map, now).message, isNull);

    final mia = member('Mia', follower: true, message: said(MessageKind.onMyWay, 2));
    expect(onlyWatches(mia, now), isFalse);
    expect(viewOf(en, mia, map, now).status, 'Following in the browser');
    expect(viewOf(en, mia, map, now).message?.kind, MessageKind.onMyWay);
    expect(onlyWatches(member('Mia', follower: true), now), isTrue);
    expect(onlyWatches(member('Josh', paused: true), now), isFalse);
  });

  test('starts with the largest crowd, not with somebody at home', () {
    const home = GeoPoint(52, 13);
    expect(crowd([home, bottom, top]), [bottom, top]);
    expect(crowd([home]), [home]);
  });

  test('draws the shared route as far as each lift and piste is used', () {
    const middle = GeoPoint(47.005, 10.5);
    RouteStop stop(GeoPoint p, String id) =>
        RouteStop(lat: p.lat, lon: p.lon, label: id, featureId: id);
    final route = SharedRoute(
      name: 'Lap',
      stops: [stop(bottom, 'l'), stop(top, 'l'), stop(middle, 'p')],
      byMemberId: 'a',
      setAt: now,
    );
    final drawn = drawRoute(route, map);
    expect(drawn.lines.first, [bottom, top]);
    expect(distanceM(drawn.lines.last.first, top), lessThan(5));
    expect(drawn.places, hasLength(2));
    expect(distanceM(drawn.places.first, bottom), lessThan(5));
    expect(distanceM(drawn.places.last, top), lessThan(5));

    final elsewhere = SharedRoute(
      name: '',
      stops: [stop(const GeoPoint(46, 9), 'x'), stop(const GeoPoint(46.1, 9), 'y')],
      byMemberId: 'a',
      setAt: now,
    );
    expect(drawRoute(elsewhere, map).lines, isEmpty);
  });

  test('initials', () {
    expect(
      [
        for (final n in ['Josh', 'Ben Kurz', ' ', 'É']) initialsOf(n),
      ],
      ['Jo', 'BK', '?', 'É'],
    );
  });
}

class _BrokenMap implements SkiMap {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('broken');
}
