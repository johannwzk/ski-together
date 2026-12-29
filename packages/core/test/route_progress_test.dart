import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

import 'synthetic_map.dart';

/// As in planner_test: two lifts with a run each, and a traverse between them.
final _west = lift('west', [at(0, 0), at(0, 1200)]);
final _east = lift('east', [at(1000, 0), at(1000, 1200)]);
final _map = mapOf(lifts: [
  _west,
  _east,
], pistes: [
  piste('west-run', [at(120, 1190), at(250, 600), at(120, 10), at(20, 0)]),
  piste('east-run', [at(1020, 1190), at(1200, 600), at(1020, 10)]),
  piste('traverse', [at(20, 1200), at(600, 900), at(1190, 640)]),
]);

final _start = DateTime.utc(2027, 1, 2, 9);
DateTime _min(num minutes) => _start.add(Duration(seconds: (minutes * 60).round()));

LivePosition _seen(GeoPoint p, num minutes, {String? lift, bool run = false, double? speed}) =>
    LivePosition(
      lat: p.lat,
      lon: p.lon,
      time: _min(minutes),
      speed: speed,
      activity: lift != null
          ? Activity(kind: ActivityKind.lift, featureId: lift)
          : run
              ? const Activity(kind: ActivityKind.run)
              : null,
    );

void main() {
  final router = SkiRouter(_map, rideSeconds: (_) => 300);
  final planner = RoutePlanner(router, const SkierProfile());
  RouteTrack trackOf(List<String> ids) => RouteTrack(
      ids.fold(planner.begin(planner.startNear(at(0, 0))!), (p, id) => planner.add(p, id)!));

  // Three laps on west, over to east, and down there.
  final track = trackOf([
    'west', 'west-run', 'west', 'west-run', 'west', 'traverse', 'east-run', 'east', 'east-run', //
  ]);

  test('knows times and places along the route', () {
    expect(track.secondsTo(0, 1), 0);
    expect(track.secondsTo(track.metres, 1), closeTo(track.plan.secondsAt(1), 1));
    expect(track.secondsTo(track.stepEndM(0), 1), closeTo(300 + liftWaitSeconds(_west), 1));
    expect(track.secondsTo(track.metres, 2), lessThan(track.secondsTo(track.metres, 1)));
    expect(distanceM(track.placeAt(track.stepEndM(0)), at(0, 1200)), lessThan(5));
    expect(track.stepAt(track.stepStartM(4) + 10), 4);
    expect(lineLengthM(track.lineFrom(track.metres - 500)), closeTo(500, 5));
    expect(lineLengthM(track.lineUntil(500)), closeTo(500, 5));
  });

  group('follows someone', () {
    test('through all laps', () {
      RouteProgress? progress;
      final times = RouteForecast(track, pace: 1, now: _start);
      for (var i = 0; i < track.plan.steps.length; i++) {
        for (final part in const [0.1, 0.5, 0.9]) {
          final m = track.stepStartM(i) + part * (track.stepEndM(i) - track.stepStartM(i));
          progress = track.locate(
              _seen(track.placeAt(m), times.timeAt(m).difference(_start).inSeconds / 60),
              last: progress);
          expect(progress.isOnRoute, isTrue, reason: 'step $i at $part');
          expect(progress.metres, closeTo(m, 60), reason: 'step $i at $part');
        }
      }
      expect(progress!.isDone, isFalse);
      progress = track.locate(_seen(at(1020, 10), 90), last: progress);
      expect(progress.isDone, isTrue);
    });

    test('not to another lap while standing at the lift', () {
      final bottom = track.stepStartM(2);
      var progress = track.locate(_seen(track.placeAt(bottom - 200), 14), startAt: _start);
      for (var m = 15.0; m < 40; m += 1) {
        progress = track.locate(_seen(at(5, 3), m, speed: 0), last: progress);
      }
      expect(progress.metres, closeTo(bottom, 60));
      expect(progress.arrivedAt, _min(15));
    });

    test('on a lift, also when a piste runs right below', () {
      final progress = track.locate(_seen(at(10, 1100), 8, lift: 'west'), startAt: _start);
      expect(track.stepAt(progress.metres), 0);
      expect(track.stepAt(track.locate(_seen(at(20, 1190), 10, run: true), startAt: _start).metres),
          1);
    });

    test('finds the lap by the time since the start', () {
      final lap = track.secondsTo(track.stepStartM(2), 1) / 60;
      for (var i = 0; i < 3; i++) {
        final progress = track.locate(_seen(at(0, 600), i * lap + 6), startAt: _start);
        expect(track.stepAt(progress.metres), 2 * i);
      }
    });

    test('through a detour and a skipped step', () {
      var progress = track.locate(_seen(at(250, 600), 12), startAt: _start);
      final before = progress.metres;
      progress = track.locate(_seen(at(450, 500), 13), last: progress);
      expect(progress.isOnRoute, isFalse);
      expect(progress.offRouteM, inInclusiveRange(150, 260));
      expect(progress.metres, before);
      progress = track.locate(_seen(at(450, 500), 20), last: progress);
      expect(progress.offSince, _min(13));
      // Straight over to the east side.
      progress = track.locate(_seen(at(1000, 200), 30, lift: 'east'), last: progress);
      expect(progress.isOnRoute, isTrue);
      expect(track.stepAt(progress.metres), 7);
    });

    test('jumps to another place only once it is sure', () {
      var progress = track.locate(_seen(at(0, 300), 5), startAt: _start);
      progress = track.locate(_seen(at(1000, 600), 5.5, lift: 'east'), last: progress);
      expect(track.stepAt(progress.metres), 0);
      progress = track.locate(_seen(at(1000, 700), 6.2, lift: 'east'), last: progress);
      expect(track.stepAt(progress.metres), 0);
      progress = track.locate(_seen(at(1000, 900), 7.2, lift: 'east'), last: progress);
      expect(track.stepAt(progress.metres), 7);
    });

    test('has not started before being there', () {
      final progress = track.locate(_seen(at(-3000, -500), 1), startAt: _start);
      expect(progress.hasStarted, isFalse);
      expect(progress.metres, 0);
      expect(progress.offRouteM, greaterThan(2500));
    });
  });

  group('the first place on the route', () {
    RouteProgress first(GeoPoint p, num minutes, {String? lift}) =>
        track.locate(_seen(p, minutes, lift: lift), startAt: _start);

    test('is not a lift far ahead where someone happens to be', () {
      var progress = first(at(1000, 200), 1, lift: 'east');
      expect(progress.hasStarted, isFalse);
      expect(progress.metres, 0);
      // Up, down the piste next to it, and up again.
      for (final (i, p) in [at(1000, 1100), at(1200, 600), at(1020, 10), at(1000, 700)].indexed) {
        progress = track.locate(_seen(p, 4 + 3 * i, lift: i % 3 == 0 ? 'east' : null),
            last: progress, startAt: _start);
        expect(progress.hasStarted, isFalse, reason: 'place $i');
      }
      progress = track.locate(_seen(at(0, 100), 40, lift: 'west'), last: progress, startAt: _start);
      expect(progress.hasStarted, isTrue);
      expect(progress.isOnRoute, isTrue);
    });

    test('may be in the middle, once the others can be there', () {
      final due = track.secondsTo(track.stepStartM(7), 1) / 60;
      var progress = first(at(1000, 0), 5);
      expect(progress.hasStarted, isFalse);
      progress = track.locate(_seen(at(1000, 5), due - 5), last: progress, startAt: _start);
      expect(progress.hasStarted, isTrue);
      expect(progress.metres, closeTo(track.stepStartM(7), 60));
      expect(track.stepAt(first(at(1000, 600), due + 30, lift: 'east').metres), 7);
    });

    test('is the start for whoever is a little early', () {
      expect(first(at(0, 600), -5, lift: 'west').hasStarted, isTrue);
      expect(first(at(0, 0), -15).hasStarted, isTrue);
    });

    test('is believed after a whole step in the right order', () {
      // The group was on the traverse already when it shared the route.
      RouteProgress? progress;
      final begun = track.stepStartM(5) + 200;
      final times = RouteForecast(track, pace: 1, now: _start);
      for (var m = begun; m < track.metres - 100; m += 100) {
        final minutes = times.timeAt(m).difference(times.timeAt(begun)).inSeconds / 60;
        final lift = track.stepAt(m) == 7 ? 'east' : null;
        progress = track.locate(_seen(track.placeAt(m), minutes, lift: lift),
            last: progress, startAt: _start);
        if (m < track.stepEndM(6) - 100) expect(progress.hasStarted, isFalse, reason: '$m');
        if (m > track.stepStartM(7) + 100) {
          expect(progress.metres, closeTo(m, 60));
          expect(progress.hasStarted, isTrue);
        }
      }
    });
  });

  group('forecast', () {
    test('starts now or as planned', () {
      final now = RouteForecast(track, pace: 1, now: _start);
      expect(now.endOf(0), _start.add(Duration(seconds: 300 + liftWaitSeconds(_west).round())));
      expect(now.end.difference(_start).inSeconds, closeTo(track.plan.secondsAt(1), 1));
      final later = RouteForecast(track, pace: 1, now: _start, startAt: _min(60),
          progress: track.locate(_seen(at(0, 0), 0)));
      expect(later.end.difference(now.end), const Duration(hours: 1));
    });

    test('moves on with the clock when someone rests', () {
      final progress = track.locate(_seen(track.placeAt(track.stepStartM(5) + 300), 40, speed: 0));
      final soon = RouteForecast(track, pace: 1, now: _min(40), progress: progress);
      final late = RouteForecast(track, pace: 1, now: _min(60), progress: progress);
      expect(soon.endOf(5).isAfter(_min(40)), isTrue);
      expect(late.endOf(5), _min(60), reason: 'never in the past');
    });

    test('counts the time already spent in the queue', () {
      var progress = track.locate(_seen(at(0, 0), 0, speed: 0));
      final first = RouteForecast(track, pace: 1, now: _start, progress: progress).endOf(0);
      progress = track.locate(_seen(at(2, 2), 3, speed: 0), last: progress);
      expect(RouteForecast(track, pace: 1, now: _min(3), progress: progress).endOf(0), first);
      progress = track.locate(_seen(at(2, 2), 10, speed: 0), last: progress);
      expect(RouteForecast(track, pace: 1, now: _min(10), progress: progress).endOf(0), _min(15));
    });
  });

  group('the group', () {
    RouteMember member(String id, GeoPoint p, num minutes,
            {double pace = 1, bool away = false, num startedAgo = 0}) =>
        RouteMember(id, track.locate(_seen(p, minutes), startAt: _min(startedAgo)),
            pace: pace, away: away);

    test('is where the last of the people travelling together is', () {
      final group = groupOnRoute(track, [
        member('a', at(0, 600), 6, pace: 1.4),
        member('b', at(0, 300), 6, pace: 0.8),
        member('strayed', at(-900, 600), 6),
        member('sits out', at(0, 0), 6, away: true),
        member('no news', at(0, 0), -20, startedAgo: -20),
      ], _min(7))!;
      expect(group.memberIds, {'a', 'b'});
      expect(group.progress.metres, closeTo(300, 10));
      expect(group.pace, 0.8);
    });

    test('is the bigger half, or the one of the leader', () {
      final ahead = member('ahead', at(1000, 600), 60);
      final a = member('a', at(0, 600), 6), b = member('b', at(0, 300), 6);
      Set<String>? ids(List<RouteMember> all, {String? leader}) =>
          groupOnRoute(track, all, _min(60 + 6), leaderId: leader)?.memberIds;
      RouteMember fresh(RouteMember m) => RouteMember(m.id,
          track.locate(_seen(track.placeAt(m.progress.metres), 60, lift: 'west'), last: m.progress));
      expect(ids([ahead, fresh(a), fresh(b)]), {'a', 'b'});
      expect(ids([ahead, fresh(a)]), {'ahead'});
      expect(ids([ahead, fresh(a)], leader: 'a'), {'a'});
      expect(ids([]), isNull);
    });
  });

  group('the group, right after sharing,', () {
    RouteMember seen(String id, GeoPoint p, num minutes, {String? lift, RouteMember? before}) =>
        RouteMember(
            id,
            track.locate(_seen(p, minutes, lift: lift),
                last: before?.progress, startAt: _start));

    test('is nowhere while nobody is at the start', () {
      final all = [seen('a', at(-600, 0), 0), seen('b', at(1000, 600), 0, lift: 'east')];
      expect(groupOnRoute(track, all, _start), isNull);
    });

    test('is at the start, whatever a friend elsewhere does', () {
      final group = groupOnRoute(
          track,
          [
            seen('a', at(0, 0), 0),
            seen('b', at(10, 5), 0),
            seen('c', at(1000, 600), 0, lift: 'east'),
            seen('d', at(1010, 700), 0, lift: 'east'),
            seen('e', at(1000, 300), 0, lift: 'east'),
          ],
          _start)!;
      expect(group.memberIds, {'a', 'b'});
      expect(group.progress.metres, lessThan(60));
    });

    test('takes in a late joiner when it comes by', () {
      final due = track.secondsTo(track.stepStartM(7), 1) / 60;
      var joiner = seen('joiner', at(1000, 0), 5);
      final a = seen('a', at(0, 300), 5, lift: 'west');
      expect(groupOnRoute(track, [a, joiner], _min(5))!.memberIds, {'a'});
      joiner = seen('joiner', at(1000, 0), due, before: joiner);
      final there = RouteMember('a',
          track.locate(_seen(track.placeAt(track.stepStartM(7) - 300), due), startAt: _start));
      expect(groupOnRoute(track, [there, joiner], _min(due))!.memberIds, {'a', 'joiner'});
    });
  });

  group('catching up', () {
    RouteForecast group(double metres) => RouteForecast(track,
        pace: 1,
        now: _min(30),
        progress: track.locate(_seen(track.placeAt(metres), 30), startAt: _start));
    CatchUp? from(GeoPoint p, double groupAt, {SkierProfile skier = const SkierProfile()}) =>
        catchUp(track, router.reachFrom(p, skier), _min(30), group: group(groupAt));

    test('happens ahead of the group and at about the same time', () {
      // The group has just begun the last ride on west; from the bottom of east
      // it is best to take that lift up and wait or meet them below.
      final found = from(at(1000, 0), track.stepStartM(4) + 100)!;
      expect(found.step, greaterThanOrEqualTo(6));
      expect(found.arrival.difference(found.groupArrival!).inMinutes, lessThanOrEqualTo(3));
      expect(found.way.seconds, closeTo(found.arrival.difference(_min(30)).inSeconds, 2));
    });

    test('is never refused, even when it goes beyond the limit or takes long', () {
      final late = from(at(120, 10), track.stepEndM(7) + 50)!;
      expect(late.arrival.isAfter(late.groupArrival!), isTrue);
      expect(late.way.legs, isNotEmpty);
    });

    test('alone, leads back to the route', () {
      final found = catchUp(track, router.reachFrom(at(1000, 1200), const SkierProfile()), _start,
          fromM: track.stepStartM(5) + 100)!;
      expect(found.groupArrival, isNull);
      expect(found.step, inInclusiveRange(5, 7));
    });
  });
}
