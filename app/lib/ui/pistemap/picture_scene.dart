import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../map/map_scene.dart';

typedef PictureCourse = ({TrackLine? track, List<List<PicturePoint>> parts});

/// What a [MapScene] comes to on a piste map: only what has a certain place on it.
class PictureScene {
  PictureScene._({
    required this.scene,
    required this.me,
    required this.people,
    required this.meet,
    required this.marked,
    required this.courses,
  });

  static final empty = PictureScene._(
    scene: MapScene(skiMap: SkiMap.empty()),
    me: null,
    people: const [],
    meet: null,
    marked: null,
    courses: const [],
  );

  final MapScene scene;
  final PicturePlace? me;
  final List<(MapPerson, PicturePlace)> people;
  final PicturePlace? meet;

  /// The hut or the like that was looked for.
  final PicturePlace? marked;

  /// Highlighted lifts and pistes first, those have no track; then the route.
  final List<PictureCourse> courses;

  /// The people who cannot be shown.
  Iterable<MapPerson> get missing =>
      scene.people.where((p) => !people.any((shown) => identical(shown.$1, p)));
  bool get misses => missing.isNotEmpty || scene.me != null && me == null;
}

/// Makes [PictureScene]s, and does nothing twice that has not changed.
class PictureSceneMaker {
  PictureSceneMaker(this.placer);

  final PanoramaPlacer placer;

  var _places = <GeoPoint, PicturePlace?>{};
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
      people: [
        for (final p in scene.people)
          if (place(p.at) case final at?) (p, at),
      ],
      meet: scene.meet == null ? null : place(scene.meet!),
      marked: scene.marked == null ? null : place(scene.marked!),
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
}
