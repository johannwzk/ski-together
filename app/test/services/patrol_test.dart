import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/map/kept_patrols.dart';
import 'package:skitogether/map/map_repository.dart';
import 'package:skitogether/ui/demo/demo_patrols.dart';

String _list(int version, String number, {int v = 1}) => jsonEncode({
  'v': v,
  'version': version,
  'patrols': [
    const SkiPatrol(id: 'A', name: 'A', points: [GeoPoint(47, 10)]).toJson()..['number'] = number,
  ],
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late AppDb db;
  http.Response? answer;
  var asked = 0;
  var now = DateTime(2027, 1, 2, 9);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('patrol');
    db = AppDb.open('${dir.path}/app.db');
    (answer, asked, now) = (null, 0, DateTime.now());
  });
  tearDown(() => dir.deleteSync(recursive: true));

  KeptPatrols opened({int bundled = 5}) => KeptPatrols(
    db: db,
    bundled: () async => _list(bundled, '+43 1 111111'),
    maps: MapRepository(
      dir: '${dir.path}/map',
      now: () => now,
      client: MockClient((request) async {
        asked++;
        expect(request.url.path, endsWith('/patrol.json'));
        return answer ?? (throw http.ClientException('offline'));
      }),
    ),
  );
  String? number(KeptPatrols p) => p.known.value.patrols.single.number;

  test('without reception there are the numbers that came with the app', () async {
    final patrols = opened();
    await patrols.refresh();
    expect(number(patrols), '+43 1 111111');
  });

  test('a correction is fetched once a day, and stays without reception', () async {
    final patrols = opened();
    answer = http.Response(_list(6, '+43 1 222222'), 200);
    await patrols.refresh();
    await patrols.refresh();
    expect(number(patrols), '+43 1 222222');
    expect(asked, 1);
    now = now.add(const Duration(days: 2));
    answer = http.Response(_list(7, '+43 1 333333'), 200);
    await patrols.refresh();
    expect(number(patrols), '+43 1 333333');

    answer = null;
    now = now.add(const Duration(days: 60));
    final later = opened();
    await later.refresh();
    expect(number(later), '+43 1 333333');
    final updated = opened(bundled: 8);
    await updated.refresh();
    expect(number(updated), '+43 1 111111', reason: 'the new app knows better');
  });

  test('nothing but a newer list takes their place', () async {
    for (final bad in [
      http.Response(_list(4, '+43 1 222222'), 200),
      http.Response(_list(9, '+43 1 222222', v: 2), 200),
      http.Response('<html>Hotel</html>', 200),
      http.Response('[]', 200),
      http.Response('', 404),
    ]) {
      answer = bad;
      final patrols = opened();
      await patrols.refresh();
      expect(number(patrols), '+43 1 111111', reason: bad.body);
      now = now.add(const Duration(days: 2));
    }
  });

  test('my own number is there again after a restart', () {
    SkiPatrol own(String number) =>
        SkiPatrol(id: 'x', name: 'X', number: number, points: const [GeoPoint(47, 10)]);
    opened()
      ..save(own('+43 1 444444'))
      ..save(own('+43 1 555555'));
    final again = opened();
    expect(again.own.value.single.number, '+43 1 555555');
    again.remove('x');
    expect(opened().own.value, isEmpty);
  });

  test('the list in the app is readable, and the demo has the same number', () async {
    final list = SkiPatrolList.fromJson(
      jsonDecode(await rootBundle.loadString('assets/patrol.json')),
    );
    expect(list.patrols.length, greaterThan(40));
    final demo = DemoPatrols().known.value.patrols.single;
    expect(list.patrols.firstWhere((p) => p.id == 'See').number, demo.number);
  });
}
