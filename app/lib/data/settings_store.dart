import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import 'database.dart';
import 'json_codec.dart';

const _key = 'settings';

/// Settings live in the database so that the recorder's isolate reads them too.
AppSettings readSettings(AppDb db) {
  final j = db.getJson(_key) as Json?;
  if (j == null) return const AppSettings();
  const d = AppSettings();
  T choice<T extends Enum>(List<T> values, Object? name, T fallback) =>
      values.firstWhere((v) => v.name == name, orElse: () => fallback);
  return AppSettings(
    name: j['name'] as String? ?? d.name,
    color: j['color'] as int? ?? d.color,
    maxDifficulty: choice(Difficulty.values, j['maxDifficulty'], d.maxDifficulty),
    theme: choice(ThemeChoice.values, j['theme'], d.theme),
    units: choice(Units.values, j['units'], d.units),
    language: j['language'] as String? ?? d.language,
    steepness: choice(SteepnessColors.values, j['steepness'], d.steepness),
    lastServer: j['lastServer'] as String? ?? d.lastServer,
    shareLiftTimes: j['shareLiftTimes'] as bool? ?? d.shareLiftTimes,
    keepScreenOn: j['keepScreenOn'] as bool? ?? d.keepScreenOn,
    onboardingDone: j['onboardingDone'] as bool? ?? d.onboardingDone,
  );
}

class DbSettingsStore implements SettingsStore {
  DbSettingsStore(this._db) : _settings = ValueNotifier(readSettings(_db));

  final AppDb _db;
  final ValueNotifier<AppSettings> _settings;

  @override
  ValueListenable<AppSettings> get settings => _settings;

  @override
  Future<void> update(AppSettings s) async {
    _db.putJson(_key, {
      'name': s.name,
      'color': s.color,
      'maxDifficulty': s.maxDifficulty.name,
      'theme': s.theme.name,
      'units': s.units.name,
      'language': s.language,
      'steepness': s.steepness.name,
      'lastServer': s.lastServer,
      'shareLiftTimes': s.shareLiftTimes,
      'keepScreenOn': s.keepScreenOn,
      'onboardingDone': s.onboardingDone,
    });
    _settings.value = s;
  }
}
