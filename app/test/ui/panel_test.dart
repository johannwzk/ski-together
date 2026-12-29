import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skitogether/ui/common/avatar.dart';
import 'package:skitogether/ui/demo/demo_map.dart';
import 'package:skitogether/ui/map/ski_map_view.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/panel.dart';

import 'harness.dart';
import 'painted_map.dart';

void main() {
  setUpUi();

  /// Where the panel begins: at its handle, above the buttons.
  double panelTop(WidgetTester tester) => tester
      .getTopLeft(
        find.descendant(of: find.byType(TogetherPanel), matching: find.byType(CustomScrollView)),
      )
      .dy;

  for (final name in ['Lena', 'Jonas', 'Nora', 'Tobi']) {
    testWidgets('the map shows $name above the panel', (tester) async {
      final world = await tester.openApp();
      await tester.pullUpPanel();
      await tester.tapText(name);
      final map = tester.state<PaintedMapState>(find.byType(PaintedMap));
      void inSight() {
        final people = tester.widget<SkiMapView>(find.byType(SkiMapView)).scene.people;
        final seen = people.where((p) => p.name == name);
        expect(seen, isNotEmpty);
        for (final p in seen) {
          final at = map.whereIs(p.at);
          expect(at.dx, inInclusiveRange(24, phone.width - 24), reason: '$name across');
          expect(at.dy, inInclusiveRange(120, panelTop(tester) - 24), reason: '$name down');
        }
      }

      inSight();
      for (var i = 0; i < 4; i++) {
        world.tick(20);
        await tester.pump(const Duration(seconds: 20));
        await tester.settle();
        inSight();
      }
    });
  }

  testWidgets('while recording the map goes along with me until it is moved', (tester) async {
    final world = await tester.openApp();
    final map = tester.state<PaintedMapState>(find.byType(PaintedMap));
    Offset me() => map.whereIs(world.recorder.live.value.last!.geo);
    Future<void> ski() async {
      world.tick(20);
      await tester.settle();
    }

    final free = Rect.fromLTRB(0, 116, phone.width - 70, panelTop(tester));
    // Close enough that a run leaves the map again and again.
    map.moveTo(world.recorder.live.value.last!.geo, 15.5);
    for (var i = 0; i < 30; i++) {
      await ski();
      expect(free.contains(me()), isTrue, reason: 'after ${(i + 1) * 20} s: ${me()}');
    }

    await tester.dragFrom(free.center, const Offset(0, 40));
    final still = map.whereIs(demoSkiMap.lifts.first.top);
    for (var i = 0; i < 30; i++) {
      await ski();
    }
    expect(map.whereIs(demoSkiMap.lifts.first.top), still);
    expect(free.contains(me()), isFalse);

    await tester.tap(find.byTooltip(S.locateMe));
    for (var i = 0; i < 10; i++) {
      await ski();
      expect(free.contains(me()), isTrue);
    }
  });

  testWidgets('every map button can be tapped on a low screen', (tester) async {
    await tester.openApp(size: smallPhone);
    for (final label in [S.layers, S.fitAll, S.locateMe]) {
      expect(find.byTooltip(label).hitTestable(), findsOneWidget, reason: label);
    }
  });

  testWidgets('pulled up, the panel ends with its content', (tester) async {
    await tester.openApp(
      prepare: (world) {
        for (final m in world.group.view.value.others.skip(2)) {
          world.group.removeMember(m.id);
        }
      },
    );
    final atRest = panelTop(tester);
    await tester.pullUpPanel();
    await tester.shoot('few-friends-light');
    expect(find.byType(Avatar).hitTestable(), findsNWidgets(2));
    final last = tester.getRect(find.byType(OutlinedButton).hitTestable().last);
    final bottom = tester.getRect(find.byType(TogetherPanel)).bottom;
    expect(bottom - last.bottom, lessThan(40));
    expect(panelTop(tester), lessThan(atRest));
  });
}
