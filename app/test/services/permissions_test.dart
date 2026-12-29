import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/recording/blocked_positions.dart';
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

  bool rough = false, precise = false, switchedOn = true;

  /// Android's answer when it is asked for the location, and how long that takes.
  Future<void> Function() onAsked = () async {};
  bool refusedOnce = false;
  int settingsOpened = 0;

  Future<Object?> _geolocator(MethodCall call) async => switch (call.method) {
    'checkPermission' => rough ? 2 : 0,
    'getLocationAccuracy' => precise ? 1 : 0,
    'isLocationServiceEnabled' => switchedOn,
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

  test('knows why a running recording gets no positions', () async {
    expect(await permissions.noPositions(), RecordingIssue.locationPermission);
    phone.rough = true;
    expect(await permissions.noPositions(), RecordingIssue.preciseLocation);
    phone.precise = true;
    expect(await permissions.noPositions(), isNull);
    phone.switchedOn = false;
    expect(await permissions.noPositions(), RecordingIssue.locationServiceOff);
  });

  test('tells once that nothing is recorded, and once that it goes on', () async {
    final told = <RecordingIssue?>[];
    Future<RecordingIssue?> Function() find = permissions.noPositions;
    late final BlockedPositions blocked;
    blocked = BlockedPositions(find: () => find(), onChange: () => told.add(blocked.issue));

    phone.rough = true;
    await blocked.look(gpsOk: true);
    expect(told, isEmpty);
    await blocked.look(gpsOk: false);
    await blocked.look(gpsOk: false);
    expect(told, [RecordingIssue.preciseLocation]);
    // No answer is no reason to say that all is well.
    find = () => throw PlatformException(code: 'gone');
    await blocked.look(gpsOk: false);
    expect(told, hasLength(1));
    find = permissions.noPositions;
    phone.precise = true;
    await blocked.look(gpsOk: false);
    expect(told, [RecordingIssue.preciseLocation, null]);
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

  test('opens the settings if the question closes by itself', () async {
    // What Android always says about the location all the time.
    phone.refusedOnce = true;
    await permissions.fix(RecordingIssue.backgroundLocation);
    expect(phone.settingsOpened, 1);
    // Looked at and left without an answer.
    phone.onAsked = () => Future.delayed(const Duration(milliseconds: 1200));
    await permissions.fix(RecordingIssue.backgroundLocation);
    expect(phone.settingsOpened, 1);
  });
}
