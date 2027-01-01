import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/common/sheets.dart';
import 'package:skitogether/ui/shell.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/suggested_place.dart';

import 'harness.dart';

void main() {
  setUpUi();

  for (final (suffix, dark, scale) in [
    ('light', false, 1.0),
    ('dark', true, 1.0),
    ('large', false, 1.3),
  ]) {
    testWidgets('says why a place is offered where most are already, $suffix', (tester) async {
      final world = await tester.openApp(dark: dark, textScale: scale);
      final view = world.group.view.value;
      final ids = [for (final m in view.group!.members) m.id];
      MeetSuggestion place(String label, {required int most, required int last, int? shortWay}) =>
          MeetSuggestion(
            label: label,
            place: const GeoPoint(47.07, 10.47),
            arrivalSeconds: {for (final id in ids) id: (id == ids.last ? last : most) * 60},
            waitSeconds: (last - most) * 60,
            shortWayFor: shortWay,
          );
      showSkiSheet<void>(
        tester.element(find.byType(Shell)),
        (_) => Column(
          children: [
            for (final (i, s) in [
              place('Bottom of Versingbahn', most: 22, last: 25),
              place('Top of Medrigjochbahn', most: 4, last: 48, shortWay: ids.length - 1),
            ].indexed)
              SuggestedPlace(suggestion: s, view: view, best: i == 0, onPressed: () async {}),
          ],
        ),
      );
      await tester.settle();
      expect(find.text(S.meetShortWay(ids.length - 1)), findsOneWidget);
      await tester.shoot('short_way_$suffix');
    });
  }
}
