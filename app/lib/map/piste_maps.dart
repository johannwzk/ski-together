import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import 'map_repository.dart';
import 'pdf_tiles.dart';

/// Loads piste maps from the resorts' websites and keeps them as tiles, in one folder per area:
/// the PDF while it is being loaded, the tiles in a folder named after the file they come
/// from, and `picture.json` once those are complete.
class KeptPisteMaps implements PisteMapController {
  KeptPisteMaps({
    required this.dir,
    required this.maps,
    required this.client,
    required this.pdf,
    this.stallLimit = const Duration(seconds: 30),
    this.waits = const [Duration(seconds: 2), Duration(seconds: 5), Duration(seconds: 10)],
    this.now = DateTime.now,
  });

  final String dir;
  final MapRepository maps;
  final http.Client client;
  final PdfTiles pdf;

  /// Bad reception: this long without a byte is a lost connection.
  final Duration stallLimit;

  /// Before trying again by itself. Every bit of progress starts this anew.
  final List<Duration> waits;
  final DateTime Function() now;

  /// Wide enough for the small numbers beside the pistes.
  static const _width = 8192;
  static const _levels = 3;

  static const _maxBytes = 100000000;
  static const _maxTries = 12;

  /// Pixels of difference between the picture and what the pairs were made for, as a part of its width.
  static const _ratioTolerance = 0.002;

  static Future<String> defaultDir() async =>
      p.join((await getApplicationSupportDirectory()).path, 'piste_maps');

  final _view = ValueNotifier(const PisteMapView());
  List<PanoramaEntry> _list = const [];
  GeoPoint? _center;
  DateTime? _asked;

  /// Whether what is known about the one looked at could not be had.
  bool _missing = false;

  /// The one looked at; `_here` follows as soon as it was read.
  String? _wanted;
  Panorama? _here;
  _Kept? _kept;
  PisteMapProblem? _problem;
  _Job? _job;

  @override
  ValueListenable<PisteMapView> get view => _view;

  void _show() {
    final here = _here;
    final job = _job?.id == here?.id ? _job : null;
    final fits = _kept?.fitting(here);
    _view.value = PisteMapView(
      here: here,
      progress: job?.progress,
      preparing: job?.preparing ?? false,
      problem: _problem,
      picture: here == null ? null : _kept?.picture(_folder(here.id).path, fits),
      newer: fits != null && fits.source!.sha256 != here!.source!.sha256,
    );
  }

  // -------------------------------------------------------------------- area

  @override
  void lookAt(GeoPoint center) {
    _center = center;
    unawaited(_look());
  }

  Future<void> _look() async {
    final asked = _asked;
    // After a failure soon again, but not with every move of the map.
    final wait = Duration(minutes: _list.isEmpty || _missing ? 1 : 10);
    if (asked == null || now().difference(asked) > wait) {
      _asked = now();
      if (_list.isEmpty) _list = await maps.pisteMaps(refresh: false);
      await _choose(refresh: false);
      _list = await maps.pisteMaps(refresh: true);
      await _choose(refresh: true);
    } else {
      await _choose(refresh: false);
    }
  }

  Future<void> _choose({required bool refresh}) async {
    final center = _center;
    final id = center == null ? null : panoramaAt(_list, center)?.id;
    if (id == _wanted && !refresh && (id == null || _here?.id == id)) return;
    _wanted = id;
    if (id == null) {
      _missing = false;
      _here = null;
      _kept = null;
      _problem = null;
      return _show();
    }
    final here = await maps.pisteMap(id, refresh: refresh);
    if (id != _wanted) return;
    _missing = here == null;
    if (_here?.id != id) _problem = null;
    _setHere(here);
    // A download may have ended meanwhile.
    await _readKept(id);
    if (id == _wanted) _show();
  }

  /// What has not changed stays the same object: the screen draws anew for another one.
  void _setHere(Panorama? map) {
    if (map?.source == null) {
      _here = null;
    } else if (_here == null || jsonEncode(_here) != jsonEncode(map)) {
      _here = map;
    }
  }

  Future<void> _readKept(String id) async {
    final kept = await _Kept.read(_picture(id));
    if (kept == null || kept.folder != _kept?.folder) _kept = kept;
  }

  Directory _folder(String id) => Directory(p.join(dir, id));
  File _picture(String id) => File(p.join(dir, id, 'picture.json'));

  // ---------------------------------------------------------------- download

  @override
  Future<void> load() async {
    final here = _here;
    if (here == null || _job != null && !_job!.cancelled) return;
    final before = _job?.ended.future;
    final job = _job = _Job(here.id);
    _problem = null;
    _show();
    await before;
    PisteMapProblem? problem;
    try {
      if (!job.cancelled) await _load(here, job);
    } on _Refused {
      problem = PisteMapProblem.moved;
    } on NoRoomForTiles {
      problem = PisteMapProblem.storageFull;
    } on FileSystemException catch (e) {
      const noSpaceLeft = 28;
      problem = e.osError?.errorCode == noSpaceLeft
          ? PisteMapProblem.storageFull
          : PisteMapProblem.unreadable;
    } on _Offline {
      problem = PisteMapProblem.offline;
    } catch (e) {
      debugPrint('Piste map failed: $e');
      problem = PisteMapProblem.unreadable;
    }
    if (job.cancelled || problem == PisteMapProblem.storageFull) await _dropDownload(here.id);
    job.ended.complete();
    if (_job != job) return;
    _job = null;
    if (_here?.id != here.id) return;
    if (!job.cancelled) _problem = problem;
    await _readKept(here.id);
    _show();
  }

  void _progress(_Job job, double share, {bool preparing = false}) {
    if (job.cancelled || _job != job) return;
    job
      ..progress = share
      ..preparing = preparing;
    _show();
  }

  Future<void> _load(Panorama map, _Job job) async {
    var source = map.source!;
    final folder = _folder(map.id)..createSync(recursive: true);
    final file = File(p.join(folder.path, 'map.pdf'));
    await _download(source.file, file, job, about: source.bytes);
    if (job.cancelled) return;
    if (!await _isPdf(file)) {
      await _dropDownload(map.id);
      throw _Refused(200);
    }
    _progress(job, 0, preparing: true);
    final path = file.path;
    final sha = await _shaOf(path);
    if (sha != source.sha256) {
      // The pairs for the resort's new file may be there already.
      final newest = await maps.pisteMap(map.id, refresh: true, maxAge: Duration.zero);
      if (newest?.source case final its? when its.sha256 == sha) {
        (map, source) = (newest!, its);
        if (_here?.id == map.id) _setHere(map);
      }
    }
    // Of a file nobody has looked at yet, the whole page is shown.
    final known = sha == source.sha256;
    final crop = known ? source.crop : PanoramaSource.wholePage;
    final page = known ? source.pdfPage : 1;
    final into = Directory(p.join(folder.path, '${sha.substring(0, 12)}-${job.hashCode}'));
    if (job.cancelled) return;
    await into.create();
    final ({int width, int height}) size;
    try {
      size = await pdf.render(
        pdf: path,
        page: page,
        crop: crop,
        width: _width,
        levels: _levels,
        into: into.path,
        onProgress: (share) => _progress(job, share, preparing: true),
      );
    } catch (_) {
      into.deleteSync(recursive: true);
      if (job.cancelled) return;
      // Loading the same file again would only end here again.
      await _dropDownload(map.id);
      rethrow;
    }
    if (job.cancelled) return into.deleteSync(recursive: true);
    await _Kept(
      folder: p.basename(into.path),
      sha256: sha,
      page: page,
      crop: crop,
      width: size.width,
      height: size.height,
      levels: _levels,
      panorama: map,
    ).write(_picture(map.id));
    await _tidyUp(folder, keep: {into.path, _picture(map.id).path});
  }

  /// Static, as nothing else may go along to the other isolate.
  static Future<String> _shaOf(String path) =>
      Isolate.run(() async => '${await sha256.bind(File(path).openRead()).first}');

  static Future<bool> _isPdf(File file) async {
    final open = await file.open();
    try {
      return latin1.decode(await open.read(5)) == '%PDF-';
    } finally {
      await open.close();
    }
  }

  static Future<void> _tidyUp(Directory folder, {required Set<String> keep}) async {
    try {
      await for (final old in folder.list()) {
        if (!keep.contains(old.path)) await old.delete(recursive: true);
      }
    } on FileSystemException {
      // It is tried again after the next download.
    }
  }

  /// Goes on where the last try ended, also after the app was closed.
  Future<void> _download(Uri url, File file, _Job job, {required int about}) async {
    var misses = 0;
    for (var i = 0; i < _maxTries; i++) {
      final before = file.existsSync() ? file.lengthSync() : 0;
      try {
        return await _try(url, file, job, about: about);
      } on http.ClientException catch (_) {
      } on IOException catch (e) {
        if (e is FileSystemException) rethrow;
      } on TimeoutException catch (_) {
      } on _Offline catch (_) {}
      if (job.cancelled) return;
      if (file.existsSync() && file.lengthSync() > before) misses = 0;
      if (misses == waits.length) break;
      await Future.any([Future<void>.delayed(waits[misses++]), job.stop.future]);
      if (job.cancelled) return;
    }
    throw const _Offline();
  }

  Future<void> _try(Uri url, File file, _Job job, {required int about}) async {
    final note = File('${file.path}.json');
    var have = file.existsSync() ? file.lengthSync() : 0;
    String? tag;
    try {
      final old = jsonDecode(note.readAsStringSync()) as Map;
      if (old['url'] == '$url') tag = old['tag'] as String?;
      if (tag != null && old['total'] == have) return;
    } on Exception catch (_) {}
    if (tag == null) have = 0;

    final request = http.AbortableRequest('GET', url, abortTrigger: job.stop.future)
      ..headers.addAll({
        'user-agent': 'SkiTogether',
        'accept-encoding': 'identity',
        if (have > 0) ...{'range': 'bytes=$have-', 'if-range': tag!},
      });
    final response = await client.send(request).timeout(stallLimit);
    final total = switch (response.statusCode) {
      200 => response.contentLength,
      206 when _startOf(response) == have => have + (response.contentLength ?? 0),
      // The file is another one by now.
      206 || 416 => null,
      >= 500 => throw const _Offline(),
      final status => throw _Refused(status),
    };
    if (response.statusCode != 200 && total == null) {
      if (note.existsSync()) note.deleteSync();
      throw const _Offline();
    }
    if ((total ?? 0) > _maxBytes) throw _Refused(200);
    if (response.statusCode == 200) {
      have = 0;
      tag = response.headers['etag'];
      // A weak one does not promise the same bytes.
      if (tag?.startsWith('W/') ?? false) tag = null;
      note.writeAsStringSync(jsonEncode({'url': '$url', 'tag': tag, 'total': total}));
    }
    final out = await file.open(
      mode: response.statusCode == 206 ? FileMode.writeOnlyAppend : FileMode.writeOnly,
    );
    try {
      var shown = -1.0;
      await for (final chunk in response.stream.timeout(stallLimit)) {
        if (job.cancelled) return;
        await out.writeFrom(chunk);
        have += chunk.length;
        if (have > _maxBytes) throw _Refused(200);
        final share = have / (total ?? (about > have ? about : have));
        if (share - shown < 0.01) continue;
        shown = share;
        _progress(job, share.clamp(0, 1));
      }
    } finally {
      await out.close();
    }
    // Some servers end a broken answer as if it were complete.
    if (total != null && have < total) throw const _Offline();
  }

  static int? _startOf(http.StreamedResponse r) => int.tryParse(
    RegExp(r'^bytes (\d+)-').firstMatch(r.headers['content-range'] ?? '')?.group(1) ?? '',
  );

  Future<void> _dropDownload(String id) async {
    for (final name in ['map.pdf', 'map.pdf.json']) {
      final file = File(p.join(dir, id, name));
      try {
        if (file.existsSync()) await file.delete();
      } on FileSystemException {
        // Written over by the next download.
      }
    }
  }

  @override
  void cancel() {
    final job = _job;
    if (job == null || job.cancelled) return;
    job.stop.complete();
    if (job.preparing) pdf.cancel();
    job
      ..progress = null
      ..preparing = false;
    _show();
  }

  @override
  Future<void> remove() async {
    final id = _here?.id;
    if (id == null) return;
    cancel();
    await _job?.ended.future;
    _kept = null;
    _problem = null;
    _show();
    try {
      // First of all, so that half of a map is never shown.
      final picture = _picture(id);
      if (picture.existsSync()) await picture.delete();
      await _folder(id).delete(recursive: true);
    } on FileSystemException {
      // Nothing there, or gone with the next download.
    }
  }
}

class _Refused implements Exception {
  const _Refused(this.status);
  final int status;
}

class _Offline implements Exception {
  const _Offline();
}

class _Job {
  _Job(this.id);

  final String id;
  final stop = Completer<void>();
  final ended = Completer<void>();
  double? progress = 0;
  bool preparing = false;

  bool get cancelled => stop.isCompleted;
}

/// What `picture.json` says about the tiles.
class _Kept {
  _Kept({
    required this.folder,
    required this.sha256,
    required this.page,
    required this.crop,
    required this.width,
    required this.height,
    required this.levels,
    required this.panorama,
  });

  final String folder;
  final String sha256;
  final int page;
  final List<double> crop;
  final int width;
  final int height;
  final int levels;

  /// What was known about the piste map when this one was loaded.
  final Panorama panorama;

  /// The pairs that belong to exactly this picture: the [newest], or else those from when it
  /// was loaded. Null when nobody has made any yet.
  Panorama? fitting(Panorama? newest) {
    for (final map in [?newest, panorama]) {
      final source = map.source!;
      if (map.id == panorama.id &&
          source.sha256 == sha256 &&
          source.pdfPage == page &&
          listEquals(source.crop, crop) &&
          (height / width - map.ratio).abs() < KeptPisteMaps._ratioTolerance) {
        return map;
      }
    }
    return null;
  }

  PisteMapPicture? _made;

  /// The same one as long as nothing has changed, so that the screen keeps its tiles.
  PisteMapPicture picture(String dir, Panorama? pairs) {
    final made = _made;
    if (made != null && identical(made.panorama, pairs)) return made;
    return _made = PisteMapPicture(
      width: width,
      height: height,
      levels: levels,
      panorama: pairs,
      tile: (level, x, y) => _tile(p.join(dir, folder, '$level', '${x}_$y.jpg')),
    );
  }

  static Future<ui.Image> _tile(String path) async {
    final buffer = await ui.ImmutableBuffer.fromFilePath(path);
    final codec = await ui.instantiateImageCodecFromBuffer(buffer);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  static Future<_Kept?> read(File file) async {
    try {
      final j = jsonDecode(await file.readAsString()) as Map<String, Object?>;
      return _Kept(
        folder: j['folder']! as String,
        sha256: j['sha256']! as String,
        page: j['page']! as int,
        crop: [for (final v in j['crop']! as List) (v as num).toDouble()],
        width: j['width']! as int,
        height: j['height']! as int,
        levels: j['levels']! as int,
        panorama: Panorama.fromJson((j['panorama']! as Map).cast()),
      );
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  Future<void> write(File file) async {
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(
      jsonEncode({
        'folder': folder,
        'sha256': sha256,
        'page': page,
        'crop': crop,
        'width': width,
        'height': height,
        'levels': levels,
        'panorama': panorama.toJson(),
      }),
      flush: true,
    );
    await temp.rename(file.path);
  }
}
