import 'dart:ui';

import 'package:flutter/widgets.dart' show WidgetsBinding;

import '../app_api.dart';
import '../data/database.dart';
import '../data/settings_store.dart';
import '../ui/language.dart';
import '../ui/strings.dart';

const _key = 'phoneLanguage';

/// To be called by the screens, which are told when the phone's language changes.
void rememberPhoneLanguage(AppDb db) {
  final phone = WidgetsBinding.instance.platformDispatcher;
  db.putJson(_key, Language.ofPhone(phone.locales).name);
}

/// The language of the notifications. The recorder has its own isolate and no
/// screen, and Android may start it again by itself.
Language recorderLanguage(AppDb db) =>
    Language.ofCode(readSettings(db).language) ??
    Language.ofCode(db.getJson(_key) as String?) ??
    Language.ofPhone(PlatformDispatcher.instance.locales);

/// The texts that Android shows without asking Dart; see `RecorderNotices.kt`.
Map<String, String> noticeTexts() => {
  'recordingShown.channel': S.noticeChannel,
  'recordingShown.channelText': S.noticeChannelText,
  'interrupted.title': S.noticeInterrupted,
  'interrupted.text': S.noticeInterruptedText,
  'interrupted.channel': S.noticeInterruptedChannel,
  'helpInterrupted.title': S.noticeMyHelpInterrupted,
  'helpInterrupted.text': S.noticeMyHelpInterruptedText,
  'paused.title': S.noticeStillPaused,
  'paused.text': S.noticeStillPausedText,
  'paused.channel': S.noticeStillPausedChannel,
  'saved.title': S.noticeSaved,
  'saved.text': S.noticeSavedText,
  'saved.channel': S.noticeSavedChannel,
  'meet.channel': S.noticeMeetChannel,
  'meetCancelled.channel': S.noticeMeetCancelled,
  'message.channel': S.noticeMessageChannel,
  'help.channel': S.noticeHelpChannel,
  'batterySaver.title': S.issueTitles[RecordingIssue.batterySaver]!,
  'batterySaver.text': S.noticeBatterySaverText,
  'batterySaver.channel': S.noticeBatterySaverChannel,
  'helpOver.channel': S.noticeHelpOverChannel,
  'skiTime.title': S.noticeSkiTimeStarted,
  'skiTime.channel': S.noticeSkiTimeStartedChannel,
  'notRecording.channel': S.noticeNotRecording,
  'skiTimeTap.title': S.noticeSkiTimeTap,
  'skiTimeTap.text': S.noticeSkiTimeTapText,
  'skiTimeTap.channel': S.noticeSkiTimeTapChannel,
  'continue': S.resume,
};
