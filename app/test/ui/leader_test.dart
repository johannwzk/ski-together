import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/common/crown.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/map/map_people.dart';

import 'harness.dart';
import 'painted_map.dart';

/// Who leads the group wears a crown, on the map and in lists.
void main() {
  setUpUi();

  for (final (dark, textScale) in [(false, 1.0), (true, 1.0), (false, 1.6)]) {
    testWidgets('leaders are told apart, dark: $dark, text: $textScale', (tester) async {
      final look = '${dark ? '_dark' : ''}${textScale > 1 ? '_large' : ''}';
      late DemoWorld world;
      world = await tester.openApp(
        inGroup: true,
        dark: dark,
        textScale: textScale,
        prepare: (w) => w.group.setAdmin('jonas', true),
      );
      PaintedMapState map() => tester.state<PaintedMapState>(find.byType(PaintedMap));
      MapPerson of(String id) =>
          [...map().markers.single, ...map().markers.standOut].firstWhere((p) => p.id == id);
      GeoPoint placeOf(String id) =>
          world.group.view.value.others.firstWhere((m) => m.id == id).position!.geo;

      map().moveTo(placeOf('jonas'), 14);
      await tester.settle();
      expect(of('jonas').leads, isTrue);
      await tester.shoot('leader$look');

      // Also among others, and when they call for help.
      final there = placeOf('jonas');
      world.group
        ..standAt('jonas', there)
        ..standAt('nora', there);
      await tester.settle();
      expect(map().markers.crowds.single.shown.first.leads, isTrue);
      await tester.shoot('leader_crowd$look');
      world.group.needHelp('jonas');
      await tester.settle();
      expect((of('jonas').leads, of('jonas').urgent), (true, true));
      await tester.shoot('leader_help$look');
      world.group.endHelpOf('jonas');

      await tester.pullUpPanel();
      await tester.shoot('leader_list$look');
      expect(
        find.byWidgetPredicate((w) => w is CustomPaint && w.foregroundPainter is CrownPainter),
        findsWidgets,
      );
    });
  }
}
