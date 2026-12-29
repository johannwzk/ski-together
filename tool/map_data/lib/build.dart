import 'dart:convert';
import 'dart:io';

import 'package:ski_core/ski_core.dart';

import 'convert.dart';
import 'places.dart';
import 'rails.dart';
import 'sections.dart';

const attribution = '© OpenStreetMap contributors, OpenSkiMap.org / OpenSkiData, Skimap.org, '
    "Who's On First, © Mapterhorn";

/// Numbers worth looking at after a build.
class BuildReport {
  int areas = 0, lifts = 0, pistes = 0, places = 0, cells = 0, bytes = 0, largestBytes = 0;
  String largestCell = '';

  @override
  String toString() => '$areas areas, $lifts lifts, $pistes pistes, $places places in $cells cells\n'
      'total ${(bytes / 1e6).toStringAsFixed(1)} MB, '
      'largest cell $largestCell with ${(largestBytes / 1e3).round()} kB';
}

/// Reads `ski_areas.geojson`, `lifts.geojson` and `runs.geojson` from [input]
/// and writes the files the app downloads to [output]. Also puts in the huts of
/// `places.geojsonseq` if that file is there.
///
/// The input is read line by line; only the compact result is kept in memory.
Future<BuildReport> buildMapData(Directory input, Directory output) async {
  final areas = <String, SkiArea>{};
  final areaIds = <String, String>{};
  await for (final feature in _features(File('${input.path}/ski_areas.geojson'))) {
    final converted = convertArea(feature);
    if (converted == null) continue;
    areas[converted.area.id] = converted.area;
    areaIds[converted.sourceId] = converted.area.id;
  }

  final places = PlaceLayer();
  final placesFile = File('${input.path}/places.geojsonseq');
  if (placesFile.existsSync()) {
    await for (final line in _lines(placesFile)) {
      final place = convertPlace(jsonDecode(line) as Json);
      if (place != null) places.add(place, line);
    }
  }

  final lifts = _Layer(), pistes = _Layer(), rails = <Lift>[], gondolas = <Lift>[];
  void addLift(Lift lift) {
    lifts.add(lift.id, lift.line, lift.areaIds, encodeLift(lift));
    if (lift.areaIds.isNotEmpty) places.seeLift(lift);
  }

  await for (final feature in _features(File('${input.path}/lifts.geojson'))) {
    final lift = convertLift(feature, areaIds);
    if (lift == null) continue;
    switch (lift.type) {
      case LiftType.funicular || LiftType.railway:
        rails.add(lift);
      case LiftType.gondola:
        gondolas.add(lift);
      case _:
        addLift(lift);
    }
  }
  joinRails(rails).forEach(addLift);
  shareRideTimes(gondolas).forEach(addLift);
  await for (final feature in _features(File('${input.path}/runs.geojson'))) {
    final piste = convertRun(feature, areaIds);
    if (piste == null) continue;
    pistes.add(piste.id, piste.line, piste.areaIds, encodePiste(piste));
    places.seePiste(piste);
  }
  final cellLifts = lifts.byCell(), cellPistes = pistes.byCell();
  final kept = places.kept().toList();
  final cellPlaces = <String, List<SkiPlace>>{};
  for (final (:place, source: _) in kept) {
    (cellPlaces[mapCellKey(place.point.lat, place.point.lon)] ??= []).add(place);
  }
  final report = BuildReport()
    ..areas = areas.length
    ..lifts = lifts.items.length
    ..pistes = pistes.items.length
    ..places = kept.length;

  Future<int> write(String name, Object text) async {
    final bytes = utf8.encode(text is String ? text : jsonEncode(text));
    await File('${output.path}/$name').writeAsBytes(bytes);
    report.bytes += bytes.length;
    return bytes.length;
  }

  await Directory('${output.path}/cells').create(recursive: true);
  for (final key in {...cellLifts.keys, ...cellPistes.keys, ...cellPlaces.keys}) {
    final l = cellLifts[key] ?? const [], p = cellPistes[key] ?? const [];
    final huts = cellPlaces[key] ?? const [];
    final ids = {for (final item in [...l, ...p]) ...item.areaIds};
    // Cable cars in cities and other lifts far from any skiing.
    if (p.isEmpty && ids.isEmpty && huts.isEmpty) continue;
    final size = await write(
      'cells/$key.json',
      '{"v":$mapFormatVersion,"areas":${jsonEncode([for (final id in ids) encodeSkiArea(areas[id]!)])},'
          '"lifts":[${l.map((i) => i.json).join(',')}],"pistes":[${p.map((i) => i.json).join(',')}]'
          '${huts.isEmpty ? '' : ',"places":${jsonEncode([for (final h in huts) encodePlace(h)])}'}}',
    );
    report.cells++;
    if (size > report.largestBytes) {
      report.largestBytes = size;
      report.largestCell = key;
    }
  }

  final sorted = areas.values.toList()..sort((a, b) => a.name.compareTo(b.name));
  await write('areas.json', {
    'v': mapFormatVersion,
    'areas': [for (final a in sorted) encodeSkiArea(a)],
  });
  // Next week's build falls back on this when the source is not available.
  await write('places.geojsonseq', kept.map((p) => '${p.source}\n').join());
  await write('meta.json', {
    'v': mapFormatVersion,
    'date': DateTime.now().toUtc().toIso8601String().substring(0, 10),
    'cellDeg': mapCellDeg,
    'cells': report.cells,
    'areas': report.areas,
    'lifts': report.lifts,
    'pistes': report.pistes,
    'places': report.places,
    'attribution': attribution,
    'licence': 'ODbL-1.0',
  });
  return report;
}

class _Item {
  _Item(this.id, this.start, this.areaIds, this.encoded, this.cells);

  final String id;
  final GeoPoint start;
  final List<String> areaIds;
  final Set<String> cells;

  /// Replaced by [json] at the end of the build.
  Map<String, Object?>? encoded;
  late final String json;
}

class _Layer {
  final items = <_Item>[];
  final _byId = <String, List<_Item>>{};

  void add(String id, List<GeoPoint> line, List<String> areaIds, Map<String, Object?> encoded) {
    final item = _Item(id, line.first, areaIds, encoded, mapCellsOfLine(line));
    items.add(item);
    (_byId[id] ??= []).add(item);
  }

  /// Finishes the items, now that ids used more than once are known.
  Map<String, List<_Item>> byCell() {
    for (final same in _byId.values) {
      // One OSM object can become several features. Numbering them by place
      // instead of file order keeps the ids equal from week to week.
      same.sort((a, b) => a.start.lat != b.start.lat
          ? a.start.lat.compareTo(b.start.lat)
          : a.start.lon.compareTo(b.start.lon));
      for (var n = 0; n < same.length; n++) {
        final item = same[n];
        item.json = jsonEncode(n == 0 ? item.encoded : {...item.encoded!, 'i': '${item.id}-${n + 1}'});
        item.encoded = null;
      }
    }
    final cells = <String, List<_Item>>{};
    for (final item in items) {
      for (final key in item.cells) {
        (cells[key] ??= []).add(item);
      }
    }
    return cells;
  }
}

Stream<String> _lines(File file) =>
    file.openRead().transform(utf8.decoder).transform(const LineSplitter());

/// The features of a GeoJSON file that has one feature per line.
Stream<Json> _features(File file) => _lines(file)
    .where((line) => line.startsWith('{"geometry"'))
    .map((line) => jsonDecode(line.endsWith(',') ? line.substring(0, line.length - 1) : line) as Json);
