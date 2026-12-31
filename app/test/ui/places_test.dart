import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/format.dart';
import 'package:skitogether/ui/map/map_hit.dart';
import 'package:skitogether/ui/map/map_scene.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/meeting.dart';
import 'package:skitogether/ui/together/panel.dart';

import 'harness.dart';
import 'painted_map.dart';

void main() {
  setUpUi();

  final hut = demoSkiMap.places.firstWhere((p) => p.name == 'Versingalpe');
  final restaurant = demoSkiMap.places.firstWhere((p) => p.name == 'Gratli');
  final toilets = demoSkiMap.places.firstWhere((p) => p.kind == PlaceKind.toilets);

  Future<void> tapPlace(WidgetTester tester, SkiPlace place) async {
    final map = tester.state<PaintedMapState>(find.byType(PaintedMap));
    map.moveTo(place.point, 15);
    await tester.settle();
    await tester.tapAt(tester.getTopLeft(find.byType(PaintedMap)) + map.whereIs(place.point));
    await tester.settle();
  }

  test('what the map does not show yet cannot be tapped', () {
    final scene = MapScene(skiMap: demoSkiMap);
    SkiPlace? at(SkiPlace p, double zoom) => hitTest(scene, p.point, 30, zoom: zoom)?.place;
    expect(at(hut, 12.5), isNull);
    expect(at(hut, 13.5), hut);
    expect(at(toilets, 13.5), isNot(toilets));
    expect(at(toilets, 15), toilets);
  });

  test('a long press at a hut takes its name', () {
    final name = placeName(demoSkiMap, hut.point, pisteTitle, top: S.liftTop, bottom: S.liftBottom);
    expect(name, 'Versingalpe');
  });

  testWidgets('two taps make a hut the meeting place', (tester) async {
    final world = await tester.openApp();
    await tapPlace(tester, hut);
    await tester.tapText(S.meetHere);
    expect(world.group.view.value.group?.meet?.label, 'Versingalpe');
  });

  for (final (inGroup, scale) in [(false, 1.0), (true, 1.0), (true, 1.3)]) {
    testWidgets('a sheet covers the panel, in a group: $inGroup, text $scale', (tester) async {
      await tester.openApp(inGroup: inGroup, textScale: scale);
      final panel = find.descendant(
        of: find.byType(TogetherPanel),
        matching: find.byType(Material),
      );
      await tester.drag(find.text(S.pause), const Offset(0, -300));
      await tester.settle();
      double buttons() => tester
          .widget<AnimatedOpacity>(
            find.ancestor(of: find.byTooltip(S.search), matching: find.byType(AnimatedOpacity)),
          )
          .opacity;
      tester.widget<SkiMapView>(find.byType(SkiMapView)).onTap!(MapHit(place: toilets));
      await tester.settle();
      final sheet = tester.getTopLeft(find.byType(BottomSheet));
      expect(sheet.dy, lessThanOrEqualTo(tester.getTopLeft(panel.first).dy));
      expect(buttons(), 0);
      await tester.closeSheet();
      expect(buttons(), 1);
    });
  }

  for (final (suffix, dark, scale) in [
    ('light', false, 1.0),
    ('dark', true, 1.0),
    ('large', false, 1.3),
  ]) {
    testWidgets('pictures, $suffix', (tester) async {
      await tester.openApp(dark: dark, textScale: scale);
      await tapPlace(tester, restaurant);
      await tester.shoot('place-$suffix');
      await tester.closeSheet();
      await tapPlace(tester, toilets);
      await tester.shoot('place-toilets-$suffix');
    });

    testWidgets('alone, $suffix', (tester) async {
      await tester.openApp(dark: dark, textScale: scale, inGroup: false);
      await tapPlace(tester, restaurant);
      expect(find.text(S.meetHere), findsNothing);
      await tester.shoot('place-alone-$suffix');
    });
  }
}
