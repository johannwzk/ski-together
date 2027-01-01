import 'dart:async';

import 'package:flutter/services.dart';

import '../app_api.dart';
import '../group/group_notices.dart';
import '../ui/format.dart';
import '../ui/strings.dart';
import 'recorder.dart';
import 'recorder_texts.dart';

/// Whether my call for help is out: not at all, during a recording, or alone.
enum KeptHelp { none, also, only }

/// Notifications besides the one that shows that the recorder runs
/// (`RecorderNotices.kt`).
class RecorderNotices implements GroupNotices {
  /// The screens have no [onContinue]: only the recorder shows that button.
  RecorderNotices({void Function()? onContinue}) {
    if (onContinue == null) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'continue') onContinue();
    });
  }

  static const _channel = MethodChannel('skitogether/notices');

  void showRecorder(RecorderNotice notice) => _call(switch (notice) {
    RecorderNotice.stillPaused => 'stillPaused',
    RecorderNotice.savedByItself => 'saved',
  });

  /// In the language in use. Android keeps them for the notices it shows when
  /// the app was stopped.
  void setTexts() => _call('texts', noticeTexts());

  /// Android keeps this too, for the notice that the phone has stopped the recorder.
  void keepHelp(KeptHelp help) => _call('texts', {'help': help.name});

  void clearPaused() => _call('clearPaused');

  void showBatterySaver() => _call('batterySaver');

  void clearBatterySaver() => _call('clearBatterySaver');

  /// Recording started by itself.
  void showSkiTime(SkiTimes times) =>
      _call('skiTime', {'text': S.noticeSkiTimeStartedText(_clock(times.from), _clock(times.to))});

  /// Takes the place of [showSkiTime] while no positions come.
  void showNotRecording(RecordingIssue issue) =>
      _call('notRecording', {'title': S.noticeNotRecording, 'text': S.issueTitles[issue]!});

  void clearSkiTime() => _call('clearSkiTime');

  @override
  void show(GroupNotice notice) => _call('group', {
    'kind': notice.kind.name,
    'title': notice.title,
    'text': notice.text,
    'member': ?notice.memberId,
    'at': ?notice.at?.millisecondsSinceEpoch,
  });

  @override
  void clear(GroupNoticeKind kind, {String? memberId}) =>
      _call('clearGroup', {'kind': kind.name, 'member': ?memberId});

  static String _clock(int minutes) =>
      const Fmt(Units.metric).time(DateTime(2026, 1, 1, 0, minutes));

  /// Only Android has them, and recording must not depend on them.
  void _call(String method, [Map<String, Object>? arguments]) =>
      unawaited(_channel.invokeMethod<void>(method, arguments).catchError((Object _) {}));
}
