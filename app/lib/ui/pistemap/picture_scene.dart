import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../map/map_scene.dart';

typedef PictureCourse = ({TrackLine? track, List<List<PicturePoint>> parts});

/// What a [MapScene] comes to on a piste map: only what has a certain place on it.
class PictureScene {
  PictureScene._({
    required this.scene,
    required this.me,
    required this.meet,
    required this.marked,
    required this.spots,
    required this.ownPlaces,
    required this.huts,
    required this.junctions,
    required this.courses,
  });

  static final empty = PictureScene._(
    scene: MapScene(skiMap: SkiMap.empty()),
    me: null,
    meet: null,
    marked: null,
    spots: const [],
    ownPlaces: const [],
    huts: const [],
    junctions: const [],
    courses: const [],
  );

  final MapScene scene;
  final PicturePlace? me;
  final PicturePlace? meet;

  /// The hut or the like that was looked for.
  final PicturePlace? marked;

  /// Places a finger has picked, and where the route goes to.
  final List<PicturePlace> spots;
  final List<(OwnPlace, PicturePlace)> ownPlaces;

  /// Huts and the like, those that matter most first.
  final List<(SkiPlace, PicturePoint)> huts;
  final List<(Junction, PicturePoint)> junctions;

  /// Highlighted lifts and pistes first, those have no track; then the route.
  final List<PictureCourse> courses;
}

/// Makes [PictureScene]s, and does nothing twice that has not changed.
class PictureSceneMaker {
  PictureSceneMaker(this.placer);

  final PanoramaPlacer placer;

  var _places = <GeoPoint, PicturePlace?>{};
  (List<SkiPlace>, List<(SkiPlace, PicturePoint)>)? _huts;
  (List<Junction>, List<(Junction, PicturePoint)>)? _junctions;
  var _courses = <(List<GeoPoint>, List<List<PicturePoint>>)>[];

  PictureScene make(MapScene scene) {
    final places = <GeoPoint, PicturePlace?>{};
    PicturePlace? place(GeoPoint p) => places[p] ??= _places[p] ?? placer.place(p);
    final courses = <(List<GeoPoint>, List<List<PicturePoint>>)>[];
    List<List<PicturePoint>> course(List<GeoPoint> line) {
      final known = _courses.where((c) => identical(c.$1, line) || listEquals(c.$1, line));
      final (_, parts) = known.isEmpty ? (line, placer.course(line)) : known.first;
      courses.add((line, parts));
      return parts;
    }

    final made = PictureScene._(
      scene: scene,
      me: scene.me == null ? null : place(scene.me!),
      meet: scene.meet == null ? null : place(scene.meet!),
      marked: scene.marked == null ? null : place(scene.marked!),
      spots: [for (final p in scene.spots) ?place(p)],
      ownPlaces: [
        for (final p in scene.ownPlaces)
          if (place(p.at) case final at?) (p, at),
      ],
      huts: _hutsOn(scene.skiMap.places),
      junctions: _junctionsOn(scene.junctions),
      courses: [
        if (scene.marked == null)
          for (final line in scene.highlight) (track: null, parts: course(line)),
        for (final track in scene.track) (track: track, parts: course(track.points)),
      ],
    );
    _places = places;
    _courses = courses;
    return made;
  }

  /// A sign that is further off than this would point at something else.
  static const _hutWidths = 0.015;

  List<(SkiPlace, PicturePoint)> _hutsOn(List<SkiPlace> huts) {
    if (_huts case (final known, final placed) when identical(known, huts)) return placed;
    final placed = [
      for (final hut in huts)
        if (placer.place(hut.point) case final at? when at.errorWidths <= _hutWidths) (hut, at.at),
    ]..sort((a, b) => a.$1.kind.index.compareTo(b.$1.kind.index));
    _huts = (huts, placed);
    return placed;
  }

  /// Further apart than this, the painted pistes do not meet where the real ones do.
  static const _meetWidths = 0.006;

  /// Only those that at least two of their pistes put at the same place.
  List<(Junction, PicturePoint)> _junctionsOn(List<Junction> junctions) {
    if (_junctions case (final known, final placed) when identical(known, junctions)) return placed;
    final placed = [
      for (final junction in junctions)
        if (_meeting(junction) case final at?) (junction, at),
    ];
    _junctions = (junctions, placed);
    return placed;
  }

  PicturePoint? _meeting(Junction junction) {
    final ends = [
      for (final piste in junction.pistes)
        if (placer.place(junction.at, on: piste.id) case PicturePlace(:final at, :final on)
            when on == piste.id)
          at,
    ];
    if (ends.length < 2) return null;
    final x = ends.fold(0.0, (sum, p) => sum + p.x) / ends.length;
    final y = ends.fold(0.0, (sum, p) => sum + p.y) / ends.length;
    final middle = PicturePoint(x, y);
    return ends.every((p) => p.distanceTo(middle) < _meetWidths) ? middle : null;
  }
}
