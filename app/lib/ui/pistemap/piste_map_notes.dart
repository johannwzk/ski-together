import '../../app_api.dart';
import '../map/map_people.dart';
import '../strings.dart';
import 'picture_scene.dart';

/// What cannot be seen on the piste map, [missing] being friends who are somewhere else.
String? pisteMapNote(PisteMapView view, PictureScene scene, Iterable<MapPerson> missing) {
  if (view.picture?.panorama == null) return S.pisteMapNew;
  final names = {
    if (scene.scene.me != null && scene.me == null) S.you,
    for (final p in missing) p.name,
    if (scene.scene.meet != null && scene.meet == null) S.meetPoint,
  };
  return names.isEmpty ? null : S.pisteMapMissing(names.join(', '));
}
