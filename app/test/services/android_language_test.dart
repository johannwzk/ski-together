import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/data/android_language.dart';
import 'package:skitogether/data/settings_store.dart';
import 'package:skitogether/ui/language.dart';

import 'helpers.dart';

void main() {
  final messenger = TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('skitogether/language');

  /// What Android's settings say; null before Android 13.
  String? android;
  setUp(() {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'set') android = call.arguments as String;
      return call.method == 'get' ? android : null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  late String path;
  setUp(() => path = '${tempDir().path}/app.db');

  /// A start of the app.
  Future<(DbSettingsStore, AndroidLanguage)> start() async {
    final db = openDb(path);
    final settings = DbSettingsStore(db);
    final language = AndroidLanguage(db, settings);
    await language.sync();
    return (settings, language);
  }

  Future<void> choose(DbSettingsStore settings, String language) =>
      settings.update(settings.settings.value.copyWith(language: language));

  test('the last choice counts, no matter where it was made', () async {
    android = '';
    final (settings, language) = await start();
    await choose(settings, 'fr');
    await language.sync();
    expect(android, 'fr');

    android = 'it';
    await language.sync();
    expect(settings.settings.value.language, 'it');

    await choose(settings, '');
    await language.sync();
    expect(android, '');

    android = 'nl';
    await language.sync();
    android = '';
    await language.sync();
    expect(settings.settings.value.language, '');
  });

  test('quick changes of mind end with the last one', () async {
    android = '';
    final (settings, language) = await start();
    await Future.wait([
      for (final l in ['de', 'fr', '', 'nl']) choose(settings, l),
    ]);
    await language.sync();
    expect(android, 'nl');
    expect(settings.settings.value.language, 'nl');
  });

  test('a choice from before the update stays', () async {
    await choose(DbSettingsStore(openDb(path)), 'de');
    android = '';
    final (settings, _) = await start();
    expect(android, 'de');
    expect(settings.settings.value.language, 'de');
  });

  test('a change while the app was closed', () async {
    android = 'fr';
    await start();
    android = 'de';
    final (settings, _) = await start();
    expect(settings.settings.value.language, 'de');
  });

  test('older phones know only the setting of the app', () async {
    android = null;
    final (settings, language) = await start();
    await choose(settings, 'fr');
    await language.sync();
    expect(android, isNull);
    expect(settings.settings.value.language, 'fr');
  });

  test('Android offers the languages that the app speaks', () {
    final xml = File('android/app/src/main/res/xml/locales_config.xml').readAsStringSync();
    expect(
      [for (final m in RegExp('<locale android:name="(.+?)"').allMatches(xml)) m[1]],
      [for (final l in Language.values) l.name],
    );
  });
}
