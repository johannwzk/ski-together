import 'package:ski_core/ski_core.dart';

/// Ride times per lift: durations only, nothing about who rode or when.
class LiftTimeBook {
  LiftTimeBook();

  static const keepPerLift = 60;
  static const maxLifts = 20000;
  static final _id = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

  final Map<String, List<int>> _seconds = {};

  /// Returns false for values that cannot be a lift ride.
  bool add(String liftId, int seconds) {
    if (!_id.hasMatch(liftId) || seconds < 20 || seconds > 3600) return false;
    if (!_seconds.containsKey(liftId) && _seconds.length >= maxLifts) return false;
    final list = _seconds.putIfAbsent(liftId, () => []);
    list.add(seconds);
    if (list.length > keepPerLift) list.removeAt(0);
    return true;
  }

  LiftTime? of(String liftId) {
    final list = _seconds[liftId];
    if (list == null) return null;
    final sorted = [...list]..sort();
    return LiftTime(liftId: liftId, medianS: sorted[sorted.length ~/ 2], count: list.length);
  }

  Map<String, Object?> toJson() => _seconds;

  void load(Map<String, Object?> json) {
    for (final e in json.entries) {
      for (final s in e.value as List) {
        add(e.key, (s as num).toInt());
      }
    }
  }
}
