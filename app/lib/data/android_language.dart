import 'package:flutter/services.dart';

import '../app_api.dart';
import '../ui/language.dart';
import 'database.dart';

/// Since Android 13 its settings have a language for every app, next to the one in the
/// settings of this app. Both always say the same: the last choice counts, no matter where
/// it was made.
class AndroidLanguage {
  AndroidLanguage(this._db, this._settings) {
    _settings.settings.addListener(() {
      if (_here != _lastAgreed) sync();
    });
  }

  static const _channel = MethodChannel('skitogether/language');

  /// What both said last. The place that says something else was changed since.
  static const _agreed = 'androidLanguage';

  final AppDb _db;
  final SettingsStore _settings;
  Future<void> _running = Future.value();

  String get _here => _settings.settings.value.language;
  Object get _lastAgreed => _db.getJson(_agreed) ?? '';

  /// To be called whenever one of them may have changed.
  Future<void> sync() => _running = _running.then((_) => _sync());

  Future<void> _sync() async {
    try {
      final android = await _channel.invokeMethod<String>('get');
      if (android == null) return;
      final there = Language.ofCode(android)?.name ?? '';
      final here = _here;
      if (there != _lastAgreed) {
        _db.putJson(_agreed, there);
        if (here != there) {
          await _settings.update(_settings.settings.value.copyWith(language: there));
        }
      } else if (here != _lastAgreed) {
        await _channel.invokeMethod<void>('set', here);
        _db.putJson(_agreed, here);
      }
    } on PlatformException catch (_) {
    } on MissingPluginException catch (_) {}
  }
}
