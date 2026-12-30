import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/ui/demo/demo_services.dart';
import 'package:skitogether/ui/recording/record_controls.dart';
import 'package:skitogether/ui/route/route_strings.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

void main() {
  setUpUi();

  Future<void> finishDownload(WidgetTester tester) async {
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  testWidgets('one tap keeps the map, then the row is gone', (tester) async {
    final world = await tester.openApp(prepare: (w) => w.offlineMap.offer());
    expect(find.byType(BigButton).hitTestable(), findsWidgets);
    await tester.tapText(S.offlineKeep);
    expect(find.text(S.offlineLoading('See')).hitTestable(), findsOneWidget);
    await finishDownload(tester);
    expect(find.text(S.offlineLoading('See')), findsNothing);
    expect(world.offlineMap.view.value.kept, isNotNull);
  });

  testWidgets('no is an answer', (tester) async {
    await tester.openApp(prepare: (w) => w.offlineMap.offer());
    await tester.tap(find.byTooltip(S.notNow).hitTestable());
    await tester.settle();
    expect(find.text(S.offlineOffer('See')), findsNothing);
  });

  testWidgets('it waits below the friends while something else is to be known', (tester) async {
    final world = await tester.openApp(prepare: (w) => w.offlineMap.offer());
    expect(find.text(S.offlineOffer('See')).hitTestable(), findsOneWidget);
    await world.group.setAway(true);
    await tester.settle();
    expect(find.text(S.offlineOffer('See')).hitTestable(), findsNothing);
    await tester.pullUpPanel();
    await tester.scrollTo(RouteS.plan);
    expect(find.text(S.offlineOffer('See')).hitTestable(), findsOneWidget);
  });

  testWidgets('a failure can be tried again', (tester) async {
    await tester.openApp(prepare: (w) => w.offlineMap.fail());
    await tester.tapText(S.tryAgain);
    expect(find.text(S.offlineLoading('See')).hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip(S.cancel).hitTestable());
    await finishDownload(tester);
    expect(find.text(S.offlineLoading('See')), findsNothing);
  });

  testWidgets('a full storage is no bad connection', (tester) async {
    await tester.openApp(prepare: (w) => w.offlineMap.fail(storageFull: true));
    expect(find.text(S.offlineFullText).hitTestable(), findsOneWidget);
    await tester.shoot('offline-full');
    await tester.tapText(S.tabDay);
    await tester.tap(find.byTooltip(S.settings).hitTestable());
    await tester.settle();
    await tester.scrollTo(S.about);
    expect(find.text(S.offlineFullText), findsWidgets);
    expect(find.text(S.offlineFailedText), findsNothing);
    await tester.shoot('offline-set-full');
  });

  testWidgets('settings keep, refresh and remove it', (tester) async {
    await tester.openApp();
    await tester.tapText(S.tabDay);
    await tester.tap(find.byTooltip(S.settings).hitTestable());
    await tester.settle();
    await tester.scrollTo(S.about);
    await tester.tapText(S.offlineKeepArea('See', 31));
    await finishDownload(tester);
    await tester.tapText(S.refresh);
    expect(find.text(S.cancel).hitTestable(), findsOneWidget);
    await finishDownload(tester);
    await tester.tapText(S.remove);
    expect(find.text(S.offlineKeepArea('See', 31)).hitTestable(), findsOneWidget);
  });

  for (final (suffix, dark, scale) in [
    ('light', false, 1.0),
    ('dark', true, 1.0),
    ('large', false, 1.3),
  ]) {
    testWidgets('pictures, $suffix', (tester) async {
      final world = await tester.openApp(dark: dark, textScale: scale);
      final map = world.offlineMap;
      Future<void> shoot(String name, void Function() change) async {
        change();
        await tester.settle();
        await tester.shoot('$name-$suffix');
      }

      map.offer();
      await shoot('offline-offer', map.offer);
      await shoot('offline-loading', () => map.load(0.4));
      await shoot('offline-failed', map.fail);
      await tester.tapText(S.tabDay);
      await tester.tap(find.byTooltip(S.settings).hitTestable());
      await tester.settle();
      await tester.scrollTo(S.about);
      await shoot('offline-set-failed', () {});
      await shoot('offline-set-new', map.remove);
      await shoot('offline-set-loading', () => map.load(0.4));
      map.keep(map.view.value.here!);
      await finishDownload(tester);
      await shoot('offline-set-kept', () {});
    });
    testWidgets('pictures without a group, $suffix', (tester) async {
      await tester.openApp(
        dark: dark,
        textScale: scale,
        inGroup: false,
        recording: false,
        prepare: (DemoWorld w) => w.offlineMap.offer(),
      );
      await tester.shoot('offline-alone-$suffix');
    });
  }
}
