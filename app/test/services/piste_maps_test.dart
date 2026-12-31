import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/map/map_repository.dart';
import 'package:skitogether/map/pdf_tiles.dart';
import 'package:skitogether/map/piste_maps.dart';

import 'helpers.dart';

const _here = GeoPoint(46.8, 9.8);
const _farAway = GeoPoint(45.9, 7.7);

final _plan = latin1.encode('%PDF-1.7 this winter ${'x' * 5000}');
final _newPlan = latin1.encode('%PDF-1.7 next winter ${'y' * 6000}');
String _sha(List<int> bytes) => '${sha256.convert(bytes)}';

/// The data workflow's page and a resort's website.
class _Web extends http.BaseClient {
  _Web() {
    pairs(_plan);
  }

  List<int> file = _plan;
  late Map<String, Object?> _map;
  bool offline = false;
  int status = 200;

  /// The answer of the data workflow's page about a single piste map.
  int details = 200;

  /// What the data workflow's page answers for the list instead.
  (int, String)? list;

  /// The connection breaks after this many bytes, once each.
  final breaks = <int>[];

  /// Nothing more comes after the first bytes until this ends.
  Completer<void>? hold;
  final asked = <http.BaseRequest>[];

  void pairs(List<int> bytes) => _map = Panorama(
    id: 'testberg',
    name: 'Testberg',
    ratio: 0.5,
    source: PanoramaSource(
      file: Uri.parse('https://testberg.example/map.pdf'),
      page: Uri.parse('https://testberg.example/'),
      owner: 'Testberg',
      bytes: bytes.length,
      sha256: _sha(bytes),
    ),
  ).toJson();

  List<http.BaseRequest> get atResort =>
      asked.where((r) => r.url.host == 'testberg.example').toList();

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (offline) throw http.ClientException('offline');
    asked.add(request);
    if (request.url.host != 'testberg.example') {
      if (list case (final status, final body)? when request.url.path.endsWith('index.json')) {
        return http.StreamedResponse(Stream.value(utf8.encode(body)), status);
      }
      if (details != 200 && !request.url.path.endsWith('index.json')) {
        return http.StreamedResponse(const Stream.empty(), details);
      }
      final json = switch (request.url.pathSegments.last) {
        'index.json' => encodePanoramaList([
          const PanoramaEntry(
            id: 'testberg',
            name: 'Testberg',
            southWest: GeoPoint(46.7, 9.7),
            northEast: GeoPoint(46.9, 9.9),
          ),
        ]),
        _ => _map,
      };
      return http.StreamedResponse(Stream.value(utf8.encode(jsonEncode(json))), 200);
    }
    if (status != 200) return http.StreamedResponse(const Stream.empty(), status);
    final tag = '"${_sha(file)}"';
    final from = request.headers['if-range'] == tag
        ? int.parse(RegExp(r'\d+').stringMatch(request.headers['range']!)!)
        : 0;
    final end = breaks.isEmpty ? file.length : breaks.removeAt(0);
    if (end <= from) throw http.ClientException('lost');
    final abort = (request as http.Abortable).abortTrigger;
    Stream<List<int>> body() async* {
      yield file.sublist(from, from + 10);
      if (hold case final hold?) {
        await Future.any([hold.future, abort!]);
        if (!hold.isCompleted) throw http.RequestAbortedException();
      }
      yield file.sublist(from + 10, end);
      if (end < file.length) throw http.ClientException('lost');
    }

    return http.StreamedResponse(
      body(),
      from > 0 ? 206 : 200,
      contentLength: file.length - from,
      headers: {
        'etag': tag,
        if (from > 0) 'content-range': 'bytes $from-${file.length - 1}/${file.length}',
      },
    );
  }
}

class _Pdf implements PdfTiles {
  Object? error;
  Completer<void>? hold;
  final read = <List<int>>[];

  @override
  Future<({int width, int height})> render({
    required String pdf,
    required int page,
    required List<double> crop,
    required int width,
    required int levels,
    required String into,
    required void Function(double share) onProgress,
  }) async {
    read.add(File(pdf).readAsBytesSync());
    onProgress(0.5);
    await hold?.future;
    if (error case final error?) throw error;
    File(p.join(into, '0', '0_0.jpg')).createSync(recursive: true);
    return (width: width, height: width ~/ 2);
  }

  @override
  void cancel() => hold?.completeError(Exception('cancelled'));
}

void main() {
  late Directory dir;
  late _Web web;
  late _Pdf pdf;
  late DateTime now;

  KeptPisteMaps open() => KeptPisteMaps(
    dir: p.join(dir.path, 'plans'),
    maps: MapRepository(
      dir: p.join(dir.path, 'map'),
      client: web,
      base: Uri.parse('https://data.example/'),
      now: () => now,
    ),
    client: web,
    pdf: pdf,
    waits: const [Duration.zero, Duration.zero],
    now: () => now,
  );

  setUp(() {
    dir = tempDir();
    web = _Web();
    pdf = _Pdf();
    now = DateTime.now();
  });

  Future<void> until(bool Function() done) async {
    for (var i = 0; !done(); i++) {
      if (i == 500) fail('It never happened');
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  Future<KeptPisteMaps> lookHere() async {
    final maps = open()..lookAt(_here);
    await until(() => maps.view.value.here != null);
    // The question for a newer list goes on for a moment.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return maps;
  }

  List<String> kept() => [
    for (final f in Directory(p.join(dir.path, 'plans', 'testberg')).listSync()) p.basename(f.path),
  ];

  test('is offered only where there is one, and nothing is asked of the resort', () async {
    final maps = await lookHere();
    expect(maps.view.value.here!.name, 'Testberg');
    expect(maps.view.value.picture, isNull);
    maps.lookAt(_farAway);
    await until(() => maps.view.value.here == null);
    expect(web.atResort, isEmpty);
  });

  for (final (what, answer) in const [
    ('no list yet', (404, 'Not found')),
    ('no piste map on it', (200, '{"v":1,"maps":[]}')),
    ('a login page', (200, '<html>Welcome to our hotel</html>')),
    ('something odd', (200, '[1,2]')),
    ('half of it', (200, '{"v":1,"maps":[{"id":"testberg"}]}')),
    ('a list for later versions', (200, '{"v":2,"maps":"all"}')),
    ('a broken server', (500, '')),
    ('no reception', null),
  ]) {
    test('nothing is offered and nothing fails with $what', () async {
      web
        ..list = answer
        ..offline = answer == null;
      final maps = open()..lookAt(_here);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(maps.view.value.here, isNull);
      expect(maps.view.value.problem, isNull);
      await maps.load();
      expect(maps.view.value.progress, isNull);
      expect(web.atResort, isEmpty);
      expect(Directory(p.join(dir.path, 'plans')).existsSync(), isFalse);
    });
  }

  Future<void> pass(Duration time) async {
    now = now.add(time);
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }

  test('what could not be loaded is asked for again after a minute, not at once', () async {
    web.offline = true;
    final maps = open()..lookAt(_here);
    await pass(const Duration(seconds: 30));
    web.offline = false;
    maps.lookAt(_here);
    await pass(const Duration(seconds: 40));
    expect(web.asked, isEmpty);
    maps.lookAt(_here);
    await until(() => maps.view.value.here != null);
  });

  test('so are the details of one that is on the list', () async {
    web.details = 500;
    final maps = open()..lookAt(_here);
    await pass(const Duration(seconds: 30));
    expect(web.asked, hasLength(2));
    expect(maps.view.value.here, isNull);
    web.details = 200;
    maps.lookAt(_here);
    await pass(const Duration(seconds: 40));
    expect(web.asked, hasLength(2));
    maps.lookAt(_here);
    await until(() => maps.view.value.here != null);

    await pass(const Duration(minutes: 5));
    maps.lookAt(_here);
    await pass(Duration.zero);
    expect(web.asked, hasLength(3), reason: 'nothing is missing any more');
  });

  test('the next area does not have to wait for a newer list', () async {
    final maps = open()..lookAt(_farAway);
    await pass(const Duration(minutes: 2));
    maps.lookAt(_here);
    await pass(Duration.zero);
    maps.lookAt(_here);
    await until(() => maps.view.value.here != null);
  });

  test('a map that was published or withdrawn is there or gone within an hour or two', () async {
    web.list = (200, '{"v":1,"maps":[]}');
    var maps = open()..lookAt(_here);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(maps.view.value.here, isNull);

    web.list = null;
    now = now.add(const Duration(hours: 2));
    maps.lookAt(_here);
    await until(() => maps.view.value.here != null);
    await maps.load();
    expect(maps.view.value.picture, isNotNull);

    web.list = (200, '{"v":1,"maps":[]}');
    now = now.add(const Duration(hours: 2));
    maps.lookAt(_here);
    await until(() => maps.view.value.here == null);
    expect(maps.view.value.picture, isNull, reason: 'although it is still on the phone');
    maps = open()..lookAt(_here);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(maps.view.value.here, isNull);
  });

  test('is loaded once and is there without reception afterwards', () async {
    final maps = await lookHere();
    final seen = <(double?, bool)>[];
    maps.view.addListener(() => seen.add((maps.view.value.progress, maps.view.value.preparing)));
    await maps.load();
    final view = maps.view.value;
    expect(view.problem, isNull);
    expect(view.progress, isNull);
    expect(view.picture!.panorama!.id, 'testberg');
    expect((view.picture!.width, view.picture!.height), (8192, 4096));
    expect(seen, containsAllInOrder([(1.0, false), (0.5, true)]));
    expect(kept(), hasLength(2), reason: 'the PDF is no longer needed');
    expect(web.atResort.single.headers['user-agent'], 'SkiTogether');

    web.offline = true;
    final later = await lookHere();
    expect(later.view.value.picture!.panorama, isNotNull);
    expect(later.view.value.newer, isFalse);
  });

  test('goes on by itself where the connection broke', () async {
    final maps = await lookHere();
    web.breaks.addAll([2000, 4000]);
    await maps.load();
    expect(
      [for (final r in web.atResort) r.headers['range']],
      [null, 'bytes=2000-', 'bytes=4000-'],
    );
    expect(pdf.read.single, _plan);
    expect(maps.view.value.picture, isNotNull);
  });

  test('without reception says so and goes on with the next try', () async {
    final maps = await lookHere();
    web.breaks.addAll([3000, 3000, 3000, 3000]);
    // Nothing new arrives any more.
    await maps.load();
    expect(maps.view.value.problem, PisteMapProblem.offline);
    expect(maps.view.value.picture, isNull);
    final again = await lookHere();
    web.breaks.clear();
    await again.load();
    expect(web.atResort.last.headers['range'], 'bytes=3000-');
    expect(pdf.read.single, _plan);
  });

  test('begins anew when the resort changed the file in between', () async {
    final maps = await lookHere();
    web.breaks.addAll([3000, 3000, 3000, 3000]);
    await maps.load();
    web
      ..breaks.clear()
      ..file = _newPlan;
    await maps.load();
    expect(pdf.read.single, _newPlan);
  });

  test('another file is shown without any places, until there are new pairs', () async {
    web.file = _newPlan;
    var maps = await lookHere();
    await maps.load();
    expect(maps.view.value.picture, isNotNull);
    expect(maps.view.value.picture!.panorama, isNull);

    web.pairs(_newPlan);
    now = now.add(const Duration(days: 2));
    maps = open()..lookAt(_here);
    await until(() => maps.view.value.picture?.panorama != null);
    expect(web.atResort, hasLength(1), reason: 'the picture is there already');
  });

  test('pairs that arrived with the new file are asked for at once', () async {
    final maps = await lookHere();
    web
      ..file = _newPlan
      ..pairs(_newPlan);
    await maps.load();
    expect(maps.view.value.picture!.panorama!.source!.sha256, _sha(_newPlan));
  });

  test('a newer one is offered, the old one keeps its own places meanwhile', () async {
    var maps = await lookHere();
    await maps.load();
    web
      ..file = _newPlan
      ..pairs(_newPlan);
    now = now.add(const Duration(days: 8));
    maps = open()..lookAt(_here);
    await until(() => maps.view.value.newer);
    expect(maps.view.value.picture!.panorama!.source!.sha256, _sha(_plan));
    await maps.load();
    expect(maps.view.value.newer, isFalse);
    expect(maps.view.value.picture!.panorama!.source!.sha256, _sha(_newPlan));
    expect(kept(), hasLength(2));
  });

  test('can be stopped while it is loaded and while it is prepared', () async {
    final maps = await lookHere();
    web.hold = Completer();
    var loading = maps.load();
    await until(() => web.atResort.isNotEmpty);
    maps.cancel();
    expect(maps.view.value.progress, isNull);
    await loading;
    expect(maps.view.value.problem, isNull);

    web.hold = null;
    pdf.hold = Completer();
    loading = maps.load();
    await until(() => maps.view.value.preparing && pdf.read.isNotEmpty);
    maps.cancel();
    await loading;
    expect(maps.view.value.picture, isNull);
    expect(maps.view.value.problem, isNull);
    expect(kept(), isEmpty);

    pdf.hold = null;
    await maps.load();
    expect(maps.view.value.picture, isNotNull);
  });

  test('says when the resort has none there, or something else', () async {
    final maps = await lookHere();
    web.status = 404;
    await maps.load();
    expect(maps.view.value.problem, PisteMapProblem.moved);
    web
      ..status = 200
      ..file = utf8.encode('<html>Sorry, this page has moved</html>');
    await maps.load();
    expect(maps.view.value.problem, PisteMapProblem.moved);
    expect(web.atResort, hasLength(2), reason: 'a refusal is not asked again');
  });

  test('says when there is no room and leaves nothing behind', () async {
    final maps = await lookHere();
    pdf.error = NoRoomForTiles();
    await maps.load();
    expect(maps.view.value.problem, PisteMapProblem.storageFull);
    expect(kept(), isEmpty);
    pdf.error = Exception('broken');
    await maps.load();
    expect(maps.view.value.problem, PisteMapProblem.unreadable);
    expect(kept(), isEmpty);
  });

  group('on the phone', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('skitogether/pdf');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    for (final (code, text, problem) in const [
      ('unreadable', 'java.lang.OutOfMemoryError', PisteMapProblem.unreadable),
      ('unreadable', 'the process ended', PisteMapProblem.unreadable),
      ('full', 'java.io.IOException', PisteMapProblem.storageFull),
    ]) {
      test('$text leaves no picture and a plain word: $problem', () async {
        final maps = KeptPisteMaps(
          dir: p.join(dir.path, 'plans'),
          maps: MapRepository(
            dir: p.join(dir.path, 'map'),
            client: web,
            base: Uri.parse('https://data.example/'),
          ),
          client: web,
          pdf: AndroidPdfTiles(),
        )..lookAt(_here);
        await until(() => maps.view.value.here != null);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        messenger.setMockMethodCallHandler(channel, (call) async {
          // Some of the tiles were there already.
          final into = (call.arguments as Map)['into'] as String;
          File(p.join(into, '0', '0_0.jpg')).createSync(recursive: true);
          throw PlatformException(code: code, message: text);
        });
        await maps.load();
        expect(maps.view.value.problem, problem);
        expect(maps.view.value.picture, isNull);
        expect(maps.view.value.progress, isNull);
        expect(kept(), isEmpty);

        messenger.setMockMethodCallHandler(
          channel,
          (call) async => {'width': 8192, 'height': 4096},
        );
        await maps.load();
        expect(maps.view.value.problem, isNull);
        expect(maps.view.value.picture, isNotNull);
      });
    }
  });

  test('is gone after removing it', () async {
    final maps = await lookHere();
    await maps.load();
    await maps.remove();
    expect(maps.view.value.picture, isNull);
    expect(maps.view.value.here, isNotNull);
    expect(Directory(p.join(dir.path, 'plans', 'testberg')).existsSync(), isFalse);
  });
}
