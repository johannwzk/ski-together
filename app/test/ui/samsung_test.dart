import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/ui/strings.dart';

import 'harness.dart';

void main() {
  setUpUi();

  for (final (maker, shown) in [('samsung', findsOneWidget), ('Google', findsNothing)]) {
    testWidgets('what Samsung does to apps is said on a phone by $maker', (tester) async {
      const channel = MethodChannel('dev.fluttercommunity.plus/device_info');
      final messenger = tester.binding.defaultBinaryMessenger
        ..setMockMethodCallHandler(channel, (_) async => _phone(maker));
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.openApp(onMap: false);
      await tester.tap(find.byTooltip(S.settings).hitTestable());
      await tester.settle();
      await tester.scrollTo(S.about);
      expect(find.text(S.samsungTitle, skipOffstage: false), shown);
    });
  }
}

/// All that the plugin insists on.
Map<String, Object?> _phone(String maker) => {
  'version': {
    for (final k in ['codename', 'incremental', 'release']) k: '',
    'sdkInt': 36,
  },
  for (final k in [
    'board',
    'bootloader',
    'brand',
    'device',
    'display',
    'fingerprint',
    'hardware',
    'host',
    'id',
    'model',
    'product',
    'tags',
    'type',
  ])
    k: '',
  'manufacturer': maker,
  'time': 0,
  'isPhysicalDevice': true,
  'isLowRamDevice': false,
  for (final k in ['freeDiskSize', 'totalDiskSize', 'physicalRamSize', 'availableRamSize']) k: 0,
};
