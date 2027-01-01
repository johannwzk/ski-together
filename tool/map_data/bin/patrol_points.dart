import 'dart:convert';
import 'dart:io';

import 'package:ski_core/ski_core.dart';

/// Fills in `points` of the ski patrols from the map: which lifts and runs belong to whom.
///
///     dart run bin/patrol_points.dart out/cells ../../app/assets/patrol.json
///
/// All lines of its `areas` count. Where one area of the map has several patrols, each line
/// goes to the one with the nearest place in `near`. An entry without an area in the map is
/// only at the places in `near`. The output has the same bytes for the same input.
void main(List<String> args) {
  final [cells, path] = args;
  final file = File(path);
  final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  final patrols = (json['patrols']! as List).cast<Map<String, Object?>>();

  final files = Directory(cells).listSync().whereType<File>().toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  final map = mergeSkiMaps([
    for (final f in files) decodeSkiMap(jsonDecode(f.readAsStringSync()) as Map<String, Object?>),
  ]);
  final lines = [
    for (final l in map.lifts) (areas: l.areaIds, line: l.line),
    for (final p in map.pistes) (areas: p.areaIds, line: p.line),
  ];

  for (final patrol in patrols) {
    final areas = (patrol['areas']! as List).cast<String>();
    if (areas.isEmpty) {
      if (_near(patrol).isEmpty) throw StateError('${patrol['name']}: neither areas nor near');
      patrol['points'] = _packed(_near(patrol));
      continue;
    }
    final mine = [
      for (final (areas: of, :line) in lines)
        if (of.any(areas.contains))
          if (_nearest(patrols, of, line) case final it when it == null || it == patrol) line,
    ];
    if (mine.isEmpty) throw StateError('${patrol['name']}: nothing in the map');
    patrol['points'] = _packed(patrolPoints(mine));
    stdout.writeln('${patrol['name']}: ${mine.length} lifts and runs');
  }
  file.writeAsStringSync(_written(json, patrols));
}

Object? _packed(List<GeoPoint> points) =>
    SkiPatrol(id: '', name: '', points: points).toJson()['points'];

List<GeoPoint> _near(Map<String, Object?> patrol) => [
  for (final place in (patrol['near'] as List? ?? const []).cast<String>())
    if (place.split(' ') case [final lat, final lon])
      GeoPoint(double.parse(lat), double.parse(lon)),
];

/// The patrol whose place is nearest to the middle of the line, among those that share its area.
Map<String, Object?>? _nearest(
  List<Map<String, Object?>> patrols,
  List<String> areas,
  List<GeoPoint> line,
) {
  final middle = line[line.length ~/ 2];
  Map<String, Object?>? nearest;
  var least = double.infinity;
  for (final patrol in patrols) {
    if (!(patrol['areas']! as List).any(areas.contains)) continue;
    for (final place in _near(patrol)) {
      final d = distanceM(middle, place);
      if (d < least) (nearest, least) = (patrol, d);
    }
  }
  return nearest;
}

/// One fact on each line, so that a change of a number is a change of one line.
String _written(Map<String, Object?> json, List<Map<String, Object?>> patrols) {
  String fields(Map<String, Object?> of, String indent) =>
      [for (final e in of.entries) '$indent${jsonEncode(e.key)}: ${jsonEncode(e.value)}']
          .join(',\n');
  return '{\n${fields({...json}..remove('patrols'), '  ')},\n  "patrols": [\n'
      '${[for (final p in patrols) '    {\n${fields(p, '      ')}\n    }'].join(',\n')}\n  ]\n}\n';
}
