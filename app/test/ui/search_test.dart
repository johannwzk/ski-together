import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/lift_sheet.dart';
import 'package:skitogether/ui/together/map_buttons.dart';
import 'package:skitogether/ui/together/piste_sheet.dart';
import 'package:skitogether/ui/together/spot_sheet.dart';
import 'package:skitogether/ui/together/search_page.dart';

import 'harness.dart';
import 'painted_map.dart';

void main() {
  setUpUi();

  Future<void> openSearch(WidgetTester tester) async {
    await tester.tap(find.byTooltip(S.search));
    await tester.settle();
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.settle();
  }

  PaintedMapState map(WidgetTester tester) =>
      tester.state<PaintedMapState>(find.byType(PaintedMap, skipOffstage: false));
  List<List<GeoPoint>> marked(WidgetTester tester) => map(tester).widget.view.scene.highlight;

  testWidgets('a lift typed with a typo is shown above its sheet and stays marked', (tester) async {
    await tester.openApp();
    await openSearch(tester);
    await type(tester, 'versingban');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.settle();
    expect(find.byType(SearchPage), findsNothing);

    final lift = demoSkiMap.lifts.firstWhere((l) => l.name == 'Versingbahn');
    final sheet = tester.getTopLeft(find.byType(BottomSheet)).dy;
    for (final end in [lift.bottom, lift.top]) {
      expect(map(tester).whereIs(end).dy, inInclusiveRange(100, sheet));
    }
    expect(find.byType(LiftSheet), findsOneWidget);
    await tester.closeSheet();
    expect(marked(tester), [lift.line]);

    await tester.tapAt(tester.getTopLeft(find.byType(PaintedMap)) + const Offset(20, 200));
    await tester.settle();
    expect(marked(tester), isNot(contains(lift.line)));
  });

  testWidgets('one tap shows only toilets, one more goes there', (tester) async {
    await tester.openApp();
    await openSearch(tester);
    await tester.tapText(S.findKinds[FindKind.toilets]!);
    await tester.tap(find.byType(FindMark).first);
    await tester.settle();
    expect(find.byType(SpotSheet), findsOneWidget);
    final toilets = demoSkiMap.places.firstWhere((p) => p.kind == PlaceKind.toilets);
    final sheet = tester.getTopLeft(find.byType(BottomSheet)).dy;
    expect(map(tester).whereIs(toilets.point).dy, inInclusiveRange(100, sheet));
  });

  testWidgets('a piste is found by its number', (tester) async {
    await tester.openApp();
    await openSearch(tester);
    final piste = demoSkiMap.pistes.firstWhere((p) => p.ref != null && !p.ref!.contains(','));
    await type(tester, 'piste ${piste.ref}');
    await tester.tap(find.byType(FindMark).first);
    await tester.settle();
    expect(
      find.descendant(of: find.byType(PisteSheet), matching: find.text(S.pisteNumber(piste.ref!))),
      findsOneWidget,
    );
  });

  testWidgets('says so when there is nothing, and one tap clears the field', (tester) async {
    await tester.openApp();
    await openSearch(tester);
    await type(tester, 'xylophon');
    expect(find.text(S.searchNothing), findsOneWidget);
    await tester.tap(find.byTooltip(S.searchClear));
    await tester.settle();
    expect(find.byType(FindMark), findsWidgets);
  });

  for (final (status, says) in [
    (MapDataStatus.loading, S.mapLoading),
    (MapDataStatus.offline, S.mapMissing),
    (MapDataStatus.none, S.noPosition),
    (MapDataStatus.ready, S.searchNothing),
  ]) {
    testWidgets('does not say "nothing" while the map is not there: ${status.name}', (
      tester,
    ) async {
      void noMap(DemoWorld world) =>
          (world.services.mapData.view as ValueNotifier<MapDataView>).value = MapDataView(
            status: status,
            map: SkiMap(areas: const [], lifts: const [], pistes: const []),
          );
      await tester.openApp(prepare: noMap);
      expect(find.text(S.mapOffline), findsNothing);
      expect(
        find.text(S.mapMissing),
        status == MapDataStatus.offline ? findsOneWidget : findsNothing,
      );
      await openSearch(tester);
      await type(tester, 'versingbahn');
      expect(
        find.descendant(of: find.byType(SearchPage), matching: find.text(says)),
        findsOneWidget,
      );
      await tester.shoot('search-empty-${status.name}');
    });
  }

  for (final scale in [1.0, 1.3]) {
    testWidgets('every map button can be tapped on a small phone, text x$scale', (tester) async {
      await tester.openApp(textScale: scale, size: smallPhone);
      // Four in the lower corner, and the one for help.
      expect(find.byType(MapButton), findsNWidgets(5));
      expect(find.byType(MapButton).hitTestable(at: const Alignment(0, -0.9)), findsNWidgets(5));
      expect(find.byType(MapButton).hitTestable(at: const Alignment(0, 0.9)), findsNWidgets(5));
    });
  }

  for (final (suffix, dark, scale, size) in [
    ('light', false, 1.0, phone),
    ('dark', true, 1.0, phone),
    ('large', false, 1.3, smallPhone),
  ]) {
    testWidgets('pictures, $suffix', (tester) async {
      await tester.openApp(dark: dark, textScale: scale, size: size);
      await tester.shoot('search-map-$suffix');
      await openSearch(tester);
      await tester.shoot('search-near-$suffix');
      await type(tester, 'zeinis');
      await tester.shoot('search-typed-$suffix');
      await tester.tap(find.byType(FindMark).first);
      await tester.settle();
      await tester.shoot('search-lift-$suffix');
      await tester.closeSheet();
      await tester.shoot('search-marked-$suffix');
      await openSearch(tester);
      await type(tester, '12');
      await tester.tap(find.byType(FindMark).first);
      await tester.settle();
      await tester.shoot('search-piste-$suffix');
      await tester.closeSheet();
      await openSearch(tester);
      await tester.tapText(S.findKinds[FindKind.hut]!);
      await tester.shoot('search-huts-$suffix');
      await tester.tap(find.byType(FindMark).first);
      await tester.settle();
      await tester.shoot('search-hut-$suffix');
    });
  }
}
