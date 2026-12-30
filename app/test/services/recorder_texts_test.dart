import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/data/settings_store.dart';
import 'package:skitogether/recording/recorder_service.dart';
import 'package:skitogether/recording/recorder_texts.dart';
import 'package:skitogether/ui/language.dart';
import 'package:ski_core/ski_core.dart';

import 'helpers.dart';

/// The recorder runs without a screen, and Android may start it by itself.
void main() {
  final phone = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher;
  tearDown(() {
    phone.clearAllTestValues();
    language = Language.en;
  });

  test('speaks the language of the phone, as the screens saw it last', () {
    final path = '${tempDir().path}/app.db';
    phone.localesTestValue = const [Locale('de', 'AT')];
    rememberPhoneLanguage(openDb(path));
    phone.localesTestValue = const [Locale('en')];
    expect(recorderLanguage(openDb(path)), Language.de);
  });

  test('speaks the language chosen in the settings', () async {
    final path = '${tempDir().path}/app.db';
    final db = openDb(path);
    rememberPhoneLanguage(db);
    final settings = DbSettingsStore(db);
    await settings.update(settings.settings.value.copyWith(language: 'fr'));
    expect(recorderLanguage(openDb(path)), Language.fr);
  });

  test('writes the numbers of the day as the language does', () {
    const day = TrackStats(runCount: 3, skiDistanceM: 12340, descentM: 2100, maxSpeed: 20);
    expect(
      notificationText(day, Units.metric),
      '3 runs · 12.3\u00A0km · 2100\u00A0m down · max 72\u00A0km/h',
    );
    language = Language.de;
    expect(notificationText(day, Units.metric), contains('3 Abfahrten · 12,3\u00A0km'));
  });

  test('says whether my call for help is sent', () {
    MyHelp call({DateTime? sentAt, bool ended = false}) =>
        MyHelp(at: t0, sentAt: sentAt, ended: ended);
    final sent = DateTime(2026, 1, 10, 14, 5);
    String title(MyHelp call) => helpNoticeText(call, Units.metric).$1;
    String text(MyHelp call) => helpNoticeText(call, Units.metric).$2;
    expect(title(call()), 'Call for help not sent yet');
    expect(text(call()), contains('112'));
    expect(title(call(sentAt: sent)), 'Call for help sent at 14:05');
    expect(title(call(sentAt: sent, ended: true)), 'Your call for help is over');
    expect(text(call(sentAt: sent, ended: true)), isNot(contains('112')));
  });

  test('Android gets the texts of every notice it shows', () {
    final kotlin = File(
      'android/app/src/main/kotlin/io/github/johannwzk/skitogether/RecorderNotices.kt',
    ).readAsStringSync();
    // NAME(1234, "title", "text", "channel", ...
    final notices = RegExp(
      r'^ +[A-Z_]+\(\s*\d+,\s*"[^"]*",\s*"[^"]*",\s*"(\w+)"',
      multiLine: true,
    ).allMatches(kotlin);
    expect(notices.length, greaterThan(3));
    language = Language.de;
    final texts = noticeTexts();
    for (final notice in notices) {
      expect(texts, contains('${notice[1]}.channel'));
    }
  });
}
