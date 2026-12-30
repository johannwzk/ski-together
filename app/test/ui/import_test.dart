import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

void main() {
  setUpUi();

  Future<Completer<ImportResult>> start(WidgetTester tester) async {
    final result = Completer<ImportResult>();
    final world = await tester.openApp();
    (world.services.sessions as DemoSessions).nextImport = GpxImport(
      progress: ValueNotifier(null),
      result: result.future,
      undo: () async {},
    );
    await tester.tapText(S.tabHistory);
    await tester.tap(find.byTooltip(S.importDays));
    await tester.settle();
    expect(find.text(S.importReading), findsOneWidget);
    return result;
  }

  testWidgets('closing the sheet early does not stop the import', (tester) async {
    final result = await start(tester);
    await tester.closeSheet();
    expect(find.text(S.importReading), findsNothing);
    result.complete(const ImportResult(imported: 1));
    await tester.settle();
    expect(find.text('1 day added.'), findsOneWidget);
  });

  testWidgets('an import that fails says so once', (tester) async {
    final result = await start(tester);
    result.completeError(Exception('disk full'));
    await tester.settle();
    expect(find.text(S.importFailed), findsOneWidget);
    expect(find.text(S.undoImport), findsNothing);
    await tester.tapText(S.done);
    expect(find.text(S.importFailed), findsNothing);
  });

  test('says in one sentence what was added', () {
    expect(S.importDone(const ImportResult()), 'No ski days found in these files.');
    expect(S.importDone(const ImportResult(duplicates: 1)), 'This day was already there.');
    expect(S.importDone(const ImportResult(duplicates: 3)), 'All 3 were already there.');
    expect(
      S.importDone(const ImportResult(imported: 2, extended: 1, duplicates: 1)),
      '2 days added, 1 day made longer, 1 was already there.',
    );
    expect(S.importUnreadable(['a.pdf']), 'Could not be read: a.pdf');
  });
}
