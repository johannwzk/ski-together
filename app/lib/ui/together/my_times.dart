import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../clock.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import 'meeting.dart';
import 'my_place.dart';

/// Works out how long it takes me to get to some places.
mixin MyTimes<T extends StatefulWidget> on MyPlace<T> {
  /// How long I need to the places asked for last; null for no way there.
  Map<GeoPoint, double?> _myTimes = const {};
  DateTime? _asked;
  bool _busy = false;

  /// Positions wander a little, the way there stays the same.
  static const _samePlaceM = 80.0;
  static const _askAgainAfter = Duration(seconds: 30);

  GeoPoint? _known(GeoPoint place) => _myTimes.keys
      .where((p) => distanceM(p, place) < _samePlaceM)
      .fold(
        null,
        (best, p) => best == null || distanceM(p, place) < distanceM(best, place) ? p : best,
      );

  @override
  void askAgain() => setState(() => _asked = null);

  /// Called on every build; asks again only when there is something new to learn.
  Future<void> askMyTimes(List<GeoPoint> places) async {
    lookIfOld();
    if (_busy || mapComing || myPlace == null) return;
    final fresh = _asked != null && uiNow().difference(_asked!) < _askAgainAfter;
    if (fresh && places.every((p) => _known(p) != null)) return;
    _busy = true;
    _asked = uiNow();
    final times = await Meeting.of(
      context.services,
      myPlace,
      withAway: true,
      foundAt: foundAt,
    ).myTimes(places);
    _busy = false;
    if (mounted) setState(() => _myTimes = times);
  }

  /// "5 min" for me to a place; null while it is not known.
  Measure? myTimeTo(GeoPoint place) {
    final known = _known(place);
    if (myPlace == null || known == null) return null;
    return switch (_myTimes[known]) {
      null => Measure.none,
      < 45 => Measure(S.alreadyThere),
      final s => context.fmt.minutesLeft(Duration(seconds: s.round())),
    };
  }
}
