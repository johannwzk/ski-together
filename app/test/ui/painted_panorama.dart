import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/ui/demo/demo_map.dart';

const _ratio = 0.7;

/// Where the painter of this invented panorama put a place of the demo's map: seen from
/// below, and far slopes smaller.
PicturePoint painted(GeoPoint p) {
  final all = [
    for (final l in demoSkiMap.lifts) ...l.line,
    for (final q in demoSkiMap.pistes) ...q.line,
  ];
  double part(double Function(GeoPoint) of, double at) {
    final values = all.map(of);
    final low = values.reduce(math.min), high = values.reduce(math.max);
    return (at - low) / (high - low);
  }

  final right = part((p) => p.lon, p.lon), far = part((p) => p.lat, p.lat);
  return PicturePoint(
    0.5 + (right - 0.5) * (0.8 - 0.25 * far),
    _ratio * (0.92 - 0.8 * math.pow(far.clamp(0, 1), 0.8)),
  );
}

PictureLine _pair(String id, List<GeoPoint> line) {
  final length = lineLengthM(line);
  final marks = [(t: 0.0, at: painted(line.first))];
  var along = 0.0;
  for (var i = 1; i < line.length; i++) {
    along += distanceM(line[i - 1], line[i]);
    // The file tells thousandths apart.
    final t = i == line.length - 1 ? 1.0 : along / length;
    if (t - marks.last.t >= 0.002 && (t == 1 || t < 0.998)) marks.add((t: t, at: painted(line[i])));
  }
  return PictureLine(id: id, lengthM: length, marks: marks);
}

/// All lifts and pistes of the demo's map, but not those [without].
Panorama paintedPanorama({String sha256 = 'a', Set<String> without = const {}}) => Panorama(
  id: 'invented',
  name: 'Testberg',
  ratio: _ratio,
  season: '2026/27',
  source: PanoramaSource(
    file: Uri.parse('https://www.testberg.example/map.pdf'),
    page: Uri.parse('https://www.testberg.example/pistes'),
    owner: 'Bergbahnen Testberg',
    bytes: 15200000,
    sha256: sha256,
  ),
  lines: [
    for (final l in demoSkiMap.lifts)
      if (!without.contains(l.id)) _pair(l.id, l.line),
    for (final p in demoSkiMap.pistes)
      if (!without.contains(p.id)) _pair(p.id, p.line),
  ],
);

/// A picture drawn here, tile by tile.
PisteMapPicture paintedPicture(Panorama? panorama) => PisteMapPicture(
  width: 4096,
  height: (4096 * _ratio).round(),
  levels: 3,
  panorama: panorama,
  tile: (level, x, y) async => _tile(level, x, y),
);

ui.Image _tile(int level, int x, int y) {
  const side = PisteMapPicture.tilePx;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)
    ..drawRect(
      const ui.Rect.fromLTWH(0, 0, side * 1.0, side * 1.0),
      ui.Paint()..color = const ui.Color(0xffdbe9f6),
    )
    ..translate(-x * side.toDouble(), -y * side.toDouble())
    ..scale(4096 / (1 << level));
  void draw(List<GeoPoint> line, int color, double width) {
    final path = ui.Path()
      ..addPolygon([for (final p in line.map(painted)) ui.Offset(p.x, p.y)], false);
    canvas.drawPath(
      path,
      ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = width
        ..color = ui.Color(color),
    );
  }

  for (final p in demoSkiMap.pistes) {
    draw(p.line, switch (p.difficulty) {
      Difficulty.novice || Difficulty.easy => 0xff2f74c0,
      Difficulty.intermediate => 0xffd0392f,
      _ => 0xff222222,
    }, 0.006);
  }
  for (final l in demoSkiMap.lifts) {
    draw(l.line, 0xff555555, 0.003);
  }
  final picture = recorder.endRecording();
  try {
    return picture.toImageSync(side, side);
  } finally {
    picture.dispose();
  }
}

/// Loads nothing: the test says how far it is.
class FakePisteMaps implements PisteMapController {
  FakePisteMaps({Panorama? here, this.unprepared = false}) : _map = here ?? paintedPanorama() {
    view.value = PisteMapView(here: _map);
  }

  final Panorama _map;

  /// The resort has another file by now.
  final bool unprepared;

  @override
  final ValueNotifier<PisteMapView> view = ValueNotifier(const PisteMapView());
  final calls = <String>[];
  final looked = <GeoPoint>[];

  void progress(double share, {bool preparing = false}) =>
      view.value = PisteMapView(here: _map, progress: share, preparing: preparing);
  void fail(PisteMapProblem problem) => view.value = PisteMapView(here: _map, problem: problem);
  void ready() =>
      view.value = PisteMapView(here: _map, picture: paintedPicture(unprepared ? null : _map));

  /// The map looks elsewhere.
  void leave() => view.value = const PisteMapView();

  @override
  void lookAt(GeoPoint center) => looked.add(center);
  @override
  Future<void> load() async {
    calls.add('load');
    progress(0);
  }

  @override
  void cancel() {
    calls.add('cancel');
    view.value = PisteMapView(here: _map);
  }

  @override
  Future<void> remove() async {
    calls.add('remove');
    view.value = PisteMapView(here: _map);
  }
}
