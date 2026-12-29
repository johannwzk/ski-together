import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/demo/demo_services.dart' hide demoNow;
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

void main() {
  setUpUi();

  testWidgets('the days are saved with one tap in the settings', (tester) async {
    final world = await tester.openApp();
    await tester.tapText(S.tabHistory);
    await tester.tap(find.byTooltip(S.settings));
    await tester.settle();
    await tester.scrollTo(S.gpxSaveAll);
    expect(find.text(S.backupNever), findsOneWidget);
    await tester.shoot('backup-section');
    await tester.tapText(S.backupSave);
    expect(find.text(S.backupDone), findsOneWidget);
    expect(find.text(S.backupNever), findsNothing);
    expect(world.services.backup.lastSaved.value, demoNow);
  });

  testWidgets('a new phone offers to restore, and a too new backup says why not', (tester) async {
    final world = await tester.openApp(recording: false);
    (world.services.sessions as DemoSessions)
      ..clear()
      ..nextImport = GpxImport(
        progress: ValueNotifier(null),
        result: SynchronousFuture(const ImportResult(tooNew: true)),
        undo: () async {},
      );
    await tester.tapText(S.tabHistory);
    await tester.shoot('backup-empty-history');
    await tester.tapText(S.backupRestore);
    expect(find.text(S.backupTooNew), findsOneWidget);
  });
}
