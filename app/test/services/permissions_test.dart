import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/recording/permissions.dart';

/// The two plugins, as they answer on a phone.
class _Phone {
  _Phone(TestDefaultBinaryMessenger messenger) {
    messenger
      ..setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/geolocator'),
        _geolocator,
      )
      ..setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/permissions/methods'),
        _permissions,
      );
  }

  static const _denied = 0, _granted = 1;

  bool rough = false, precise = false;

  /// Android's answer when it is asked for the location, and how long that takes.
  Future<void> Function() onAsked = () async {};
  bool refusedOnce = false;
  int settingsOpened = 0;

  Future<Object?> _geolocator(MethodCall call) async => switch (call.method) {
    'checkPermission' => rough ? 2 : 0,
    'getLocationAccuracy' => precise ? 1 : 0,
    'isLocationServiceEnabled' => true,
    _ => throw MissingPluginException(call.method),
  };

  Future<Object?> _permissions(MethodCall call) async {
    switch (call.method) {
      case 'checkPermissionStatus':
        return precise ? _granted : _denied;
      case 'shouldShowRequestPermissionRationale':
        return refusedOnce;
      case 'requestPermissions':
        await onAsked();
        return {for (final p in call.arguments as List) p: precise ? _granted : _denied};
      case 'openAppSettings':
        settingsOpened++;
        return false;
    }
    throw MissingPluginException(call.method);
  }
}

void main() {
  late _Phone phone;
  const permissions = RecordingPermissions();

  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    phone = _Phone(binding.defaultBinaryMessenger);
  });

  test('only the rough location is not the same as none', () async {
    expect(await permissions.blocker(), RecordingIssue.locationPermission);
    expect(await permissions.check(), contains(RecordingIssue.locationPermission));

    phone.rough = true;
    expect(await permissions.blocker(), isNull);
    final found = await permissions.check();
    expect(found, contains(RecordingIssue.preciseLocation));
    expect(found, isNot(contains(RecordingIssue.locationPermission)));

    phone.precise = true;
    expect(await permissions.check(), isNot(contains(RecordingIssue.preciseLocation)));
  });

  test('opens the settings if Android asks no more, also on a slow phone', () async {
    phone.onAsked = () => Future.delayed(const Duration(milliseconds: 900));
    await permissions.fix(RecordingIssue.locationPermission);
    expect(phone.settingsOpened, 1);
  });

  test('a refusal is an answer, not a reason to open the settings', () async {
    phone.onAsked = () async => phone.refusedOnce = true;
    await permissions.fix(RecordingIssue.locationPermission);
    // The second time, after which Android asks no more.
    phone.onAsked = () async => phone.refusedOnce = false;
    await permissions.fix(RecordingIssue.locationPermission);
    expect(phone.settingsOpened, 0);
  });
}
