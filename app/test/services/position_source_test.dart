import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/recording/position_source.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = EventChannel('skitogether/gps');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<Object?> asked;
  late int stopped;

  setUp(() {
    asked = [];
    stopped = 0;
    messenger.setMockStreamHandler(
      channel,
      MockStreamHandler.inline(
        onListen: (arguments, events) {
          asked.add(arguments);
          events.success({
            't': 1000,
            'lat': 47.08,
            'lon': 10.46,
            'ele': 1518.5,
            'v': 0.5,
            'acc': 8.0,
          });
          events.success({
            't': 3000,
            'lat': 47.08,
            'lon': 10.46,
            'ele': null,
            'v': null,
            'acc': 40.0,
          });
        },
        onCancel: (_) => stopped++,
      ),
    );
  });
  tearDown(() => messenger.setMockStreamHandler(channel, null));

  test('a recording asks for the GPS chip', () async {
    final fix = await AndroidGps().fixes().first;
    expect(asked, [null]);
    expect((fix.lat, fix.lon, fix.ele, fix.speed, fix.accuracy), (47.08, 10.46, 1518.5, 0.5, 8.0));
    expect(fix.time, DateTime.utc(1970, 1, 1, 0, 0, 1));
  });

  test('two screens share the quicker position, and the last one stops it', () async {
    final first = <TrackPoint>[], second = <TrackPoint>[];
    final a = AndroidGps.fused.listen(first.add), b = AndroidGps.fused.listen(second.add);
    await pumpEventQueue();
    expect(asked, ['fused']);
    expect([for (final f in first) f.ele], [1518.5, null]);
    expect(second, hasLength(2));
    await a.cancel();
    await pumpEventQueue();
    expect(stopped, 0);
    await b.cancel();
    await pumpEventQueue();
    expect(stopped, 1);

    await AndroidGps.fused.first;
    expect(asked, ['fused', 'fused']);
  });
}
