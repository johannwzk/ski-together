import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import 'database.dart';
import 'json_codec.dart';

const _key = 'settings';

/// Settings live in the database so that the recorder's isolate reads them too.
AppSettings readSettings(AppDb db) =>
    settingsFromJson({...?db.getJson(_key) as Json?, ...?personOf(db)});

/// Those of the settings that say who somebody is in a group, or what this phone allows.
Json? personOf(AppDb db) => db.getJson(KeptApart.person) as Json?;

AppSettings settingsFromJson(Json j) {
  const d = AppSettings();
  T choice<T extends Enum>(List<T> values, Object? name, T fallback) =>
      values.firstWhere((v) => v.name == name, orElse: () => fallback);
  final maxDifficulty = choice(Difficulty.values, j['maxDifficulty'], d.maxDifficulty);
  return AppSettings(
    name: j['name'] as String? ?? d.name,
    color: j['color'] as int? ?? d.color,
    maxDifficulty: maxDifficulty,
    // Up to 0.2.1 nobody was asked, but some have chosen in the settings.
    pisteAsked: j['pisteAsked'] as bool? ?? maxDifficulty != d.maxDifficulty,
    skiTimesAsked: j['skiTimesAsked'] as bool? ?? d.skiTimesAsked,
    theme: choice(ThemeChoice.values, j['theme'], d.theme),
    units: choice(Units.values, j['units'], d.units),
    language: j['language'] as String? ?? d.language,
    steepness: choice(SteepnessColors.values, j['steepness'], d.steepness),
    fadeHarder: j['fadeHarder'] as bool? ?? d.fadeHarder,
    showSkiRoutes: j['showSkiRoutes'] as bool? ?? d.showSkiRoutes,
    // A part that is new in the app stays out of the simple mode, too.
    hidden: j['simple'] == true
        ? ShownPart.simple
        : {
            for (final name in j['hidden'] as List? ?? const [])
              ?ShownPart.values.where((p) => p.name == name).firstOrNull,
          },
    slopeInPercent: j['slopeInPercent'] as bool? ?? d.slopeInPercent,
    joinShortBreaks: j['joinShortBreaks'] as bool? ?? d.joinShortBreaks,
    lastServer: j['lastServer'] as String? ?? d.lastServer,
    shareLiftTimes: j['shareLiftTimes'] as bool? ?? d.shareLiftTimes,
    keepScreenOn: j['keepScreenOn'] as bool? ?? d.keepScreenOn,
    onboardingDone: j['onboardingDone'] as bool? ?? d.onboardingDone,
    panelLow: j['panelLow'] as bool? ?? d.panelLow,
    refused: {
      for (final name in j['refused'] as List? ?? const [])
        ?RecordingIssue.values.where((i) => i.name == name).firstOrNull,
    },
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
    final all = {
      'name': s.name,
      'color': s.color,
      'maxDifficulty': s.maxDifficulty.name,
      'pisteAsked': s.pisteAsked,
      'skiTimesAsked': s.skiTimesAsked,
      'theme': s.theme.name,
      'units': s.units.name,
      'language': s.language,
      'steepness': s.steepness.name,
      'fadeHarder': s.fadeHarder,
      'showSkiRoutes': s.showSkiRoutes,
      'simple': setEquals(s.hidden, ShownPart.simple),
      'hidden': [for (final p in s.hidden) p.name],
      'slopeInPercent': s.slopeInPercent,
      'joinShortBreaks': s.joinShortBreaks,
      'lastServer': s.lastServer,
      'shareLiftTimes': s.shareLiftTimes,
      'keepScreenOn': s.keepScreenOn,
      'onboardingDone': s.onboardingDone,
      'panelLow': s.panelLow,
      'refused': [for (final i in s.refused) i.name],
    };
    final (:person, :rest) = KeptApart.splitSettings(all);
    _db.transaction(() {
      _db.putJson(KeptApart.person, person);
      _db.putJson(_key, rest);
    });
    _settings.value = s;
  }
}
