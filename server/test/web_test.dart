import 'package:ski_core/ski_core.dart';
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
  }) => Member(
    id: name,
    name: name,
    color: 0x1E88E5,
    paused: paused,
    awaySince: awaySince,
    position: paused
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
    expect(josh.status, matches(r'^Skiing piste 11, bottom in ~\d+ min$'));
    expect(josh.note, isNull);
    expect(josh.label, 'Josh');

    const lift = Activity(kind: ActivityKind.lift, featureId: 'l');
    final mia = viewOf(en, member('Mia', activity: lift, at: bottom), map, now);
    expect(mia.status, matches(r'^On Sunny, top in ~\d+ min$'));
  });

  test('says when a place is only estimated or old', () {
    final later = viewOf(en, member('Josh', activity: run, ago: 80), map, now);
    expect(later.note, 'Estimated, last seen 1 min ago');

    final old = viewOf(en, member('Ben', ago: 1500), map, now);
    expect(old.status, 'Last seen 25 min ago');
    expect(old.label, 'Ben, 25 min ago');
    expect(old.old, isTrue);
  });

  test('says it in the language of the page', () {
    final josh = member('Josh', activity: run);
    expect(viewOf(de, josh, map, now).status, matches(r'^Fährt Piste 11, unten in ~\d+ min$'));
    expect(viewOf(it, josh, map, now).status, matches(r'^Scia sulla pista 11, in fondo tra ~'));
    expect(viewOf(de, member('Ben', ago: 1500), map, now).label, 'Ben, vor 25 min');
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
