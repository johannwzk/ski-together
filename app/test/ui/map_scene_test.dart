import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/map/map_scene.dart';

/// 1 km straight down: [first] metres of height on the first half, [second] on the other.
Piste _piste(double lon, double first, double second) => Piste(
  id: '$lon',
  difficulty: Difficulty.easy,
  line: [GeoPoint(47, lon), GeoPoint(46.991, lon)],
  profile: [
    for (var i = 0; i <= 40; i++)
      2000 - (i <= 20 ? first * i / 20 : first + second * (i - 20) / 20),
  ],
);

void main() {
  test('steepness is one feature a shade and leaves no gaps in a piste', () {
    final skiMap = SkiMap(
      areas: const [],
      lifts: const [],
      pistes: [for (var i = 0; i < 50; i++) _piste(10 + i / 100, 60, 200)],
    );
    final data =
        MapScene(
              skiMap: skiMap,
              coloring: PisteColoring.steepness,
            ).sources(dark: false)['steepness']!()!
            as Map;
    final features = (data['features'] as List).cast<Map>();
    final colors = [for (final f in features) (f['properties'] as Map)['color']];
    expect(colors.toSet(), hasLength(colors.length));
    expect(colors.length, inInclusiveRange(2, 31));

    final pieces = [
      for (final f in features)
        for (final line in (f['geometry'] as Map)['coordinates'] as List)
          if ((line as List).first case [10.0, _]) line,
    ]..sort((a, b) => ((b.first as List)[1] as num).compareTo((a.first as List)[1] as num));
    expect(pieces.first.first, [10.0, 47.0]);
    expect(pieces.last.last, [10.0, 46.991]);
    for (var i = 0; i + 1 < pieces.length; i++) {
      expect(pieces[i].last, pieces[i + 1].first);
    }
  });
}
