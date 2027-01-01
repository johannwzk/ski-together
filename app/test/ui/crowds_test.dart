import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/map/crowds.dart';
import 'package:skitogether/ui/map/map_people.dart';
import 'package:skitogether/ui/together/crowd_sheet.dart';
import 'package:skitogether/ui/together/friend_panel.dart';

import 'harness.dart';
import 'painted_map.dart';

/// On a screen where a degree is a pixel, turned so that lat is down.
Offset? onScreen(GeoPoint at) => Offset(at.lon, at.lat);

MapPerson person(
  String id,
  double x, {
  bool urgent = false,
  bool watched = false,
  bool old = false,
}) => MapPerson(
  id: id,
  name: id,
  color: 0xD6249F,
  at: GeoPoint(0, x),
  urgent: urgent,
  watched: watched,
  old: old,
);

/// Who is drawn together, and who alone: "ab c".
String sorted(Markers markers) => [
  for (final c in markers.crowds) c.people.map((p) => p.id).join(),
  for (final p in markers.single) p.id,
].join(' ');

void main() {
  late CrowdKeeper keeper;
  setUp(() => keeper = CrowdKeeper());

  String arrange(List<MapPerson> people, {double? me}) => sorted(
    keeper.arrange(MapPeople(people: people, me: me == null ? null : GeoPoint(0, me)), onScreen),
  );

  test('markers that would cover each other become one', () {
    expect(arrange([person('a', 0), person('b', 25), person('c', 80)]), 'ab c');
    expect(arrange([person('a', 0), person('b', 40), person('c', 90)]), 'ab c');
    expect(
      CrowdKeeper().arrange(MapPeople(people: [person('a', 0), person('b', 40)]), onScreen).crowds,
      isEmpty,
    );
  });

  test('it takes more to part than to meet', () {
    final seen = <String>{};
    for (final x in [38.0, 34.0, 37.0, 33.0, 39.0, 47.0]) {
      seen.add(arrange([person('a', 0), person('b', x)]));
    }
    expect(seen, {'a b', 'ab'});
    expect(arrange([person('a', 0), person('b', 49)]), 'a b');
    expect(arrange([person('a', 0), person('b', 40)]), 'a b');
  });

  test('a row of people is stable however often it is looked at', () {
    final row = [for (var i = 0; i < 12; i++) person(String.fromCharCode(97 + i), i * 17.0)];
    final first = arrange(row);
    for (var i = 0; i < 10; i++) {
      expect(arrange(row), first);
    }
  });

  test('somebody who needs help or is watched is never hidden', () {
    final all = [
      person('a', 0),
      person('b', 1),
      person('c', 2, urgent: true),
      person('d', 3, watched: true),
    ];
    final markers = keeper.arrange(MapPeople(people: all), onScreen);
    expect(sorted(markers), 'ab');
    expect(markers.standOut.map((p) => p.id), ['c', 'd']);
  });

  test('nobody is hidden behind somebody who needs help', () {
    final all = [person('a', 0), person('b', 2, urgent: true), person('c', 60)];
    final markers = keeper.arrange(MapPeople(people: all), onScreen);
    expect(sorted(markers), 'a c');
    expect(markers.single.single.id, 'c');
  });

  test('a sign has three circles at most', () {
    final crowd = MapCrowd([for (final id in 'abcde'.split('')) person(id, 0)]);
    expect((crowd.shown.length, crowd.more, crowd.circles), (2, 3, 3));
    final three = MapCrowd(crowd.people.take(3).toList());
    expect((three.shown.length, three.more, three.circles), (3, 0, 3));
  });

  test('whoever is on my own dot stands above it', () {
    final markers = keeper.arrange(
      MapPeople(people: [person('a', 10)], me: const GeoPoint(0, 0)),
      onScreen,
    );
    expect(markers.single, isEmpty);
    expect(markers.crowds.single.people.single.id, 'a');
    // The sign is no crowd to look into.
    final hit = markers.hitAt(const Offset(10, -20), onScreen, near: onScreen)!;
    expect(hit.person?.id, 'a');
  });

  group('on the map', () {
    setUpUi();

    late DemoWorld world;
    final top = demoSkiMap.lifts.first.top;

    /// [metres] north of the top of a lift.
    GeoPoint near(double metres) => GeoPoint(top.lat + metres / 111320, top.lon);

    PaintedMapState map(WidgetTester tester) => tester.state(find.byType(PaintedMap));

    Future<void> gather(
      WidgetTester tester, {
      required double apartM,
      int count = 2,
      bool dark = false,
      double textScale = 1,
      double zoom = 14,
    }) async {
      world = await tester.openApp(inGroup: true, dark: dark, textScale: textScale);
      for (final (i, id) in ['lena', 'jonas', 'nora', 'tobi'].take(count).indexed) {
        world.group.standAt(id, near(i * apartM));
      }
      map(tester).moveTo(near(-120), zoom);
      await tester.settle();
    }

    Future<void> tapCrowd(WidgetTester tester) async {
      final at = map(tester).whereIs(map(tester).markers.crowds.single.at);
      await tester.tapAt(tester.getTopLeft(find.byType(PaintedMap)) + at - const Offset(0, 25));
      await tester.settle();
    }

    for (final (dark, textScale) in [(false, 1.0), (true, 1.0), (false, 1.6)]) {
      testWidgets('friends in one place are listed, dark: $dark, text: $textScale', (tester) async {
        await gather(tester, apartM: 4, count: 4, dark: dark, textScale: textScale);
        final look = '${dark ? '_dark' : ''}${textScale > 1 ? '_large' : ''}';
        expect(map(tester).markers.crowds.single.people, hasLength(4));
        await tester.shoot('crowd$look');
        await tapCrowd(tester);
        expect(find.byType(CrowdSheet), findsOneWidget);
        await tester.shoot('crowd_list$look');
        await tester.tap(
          find.descendant(of: find.byType(CrowdSheet), matching: find.text('Jonas')),
        );
        await tester.settle();
        expect(find.byType(CrowdSheet), findsNothing);
        expect(find.byType(FriendPanel), findsOneWidget);
        // Now on his own, with the others still together.
        final markers = map(tester).markers;
        expect(markers.standOut.single.name, 'Jonas');
        expect(markers.crowds.single.people, hasLength(3));
        await tester.shoot('crowd_followed$look');
      });
    }

    testWidgets('a tap goes near enough to see them one by one', (tester) async {
      await gather(tester, apartM: 150, count: 4, zoom: 12);
      expect(map(tester).markers.crowds, hasLength(1));
      await tapCrowd(tester);
      expect(find.byType(CrowdSheet), findsNothing);
      expect(map(tester).markers.crowds, isEmpty);
      await tester.shoot('crowd_parted');
    });

    testWidgets('a call for help is next to the others', (tester) async {
      await gather(tester, apartM: 4, count: 3);
      world.group.needHelp('jonas');
      await tester.settle();
      expect(map(tester).markers.standOut.single.urgent, isTrue);
      expect(map(tester).markers.crowds.single.people, hasLength(2));
      await tester.shoot('crowd_help');
    });
  });
}
