import 'dart:async';

import 'package:flutter/services.dart';

import '../app_api.dart';
import '../ui/format.dart';
import '../ui/strings.dart';
import 'group_news.dart';
import 'recorder.dart';
import 'recorder_texts.dart';

/// Notifications besides the one that shows that the recorder runs
/// (`RecorderNotices.kt`).
class RecorderNotices {
  RecorderNotices({required void Function() onContinue}) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'continue') onContinue();
    });
  }

  static const _channel = MethodChannel('skitogether/notices');

  void show(RecorderNotice notice) => _call(switch (notice) {
    RecorderNotice.stillPaused => 'stillPaused',
    RecorderNotice.savedByItself => 'saved',
  });

  /// In the language in use. Android keeps them for the notices it shows when
  /// the app was stopped.
  void setTexts() => _call('texts', noticeTexts());

  void clearPaused() => _call('clearPaused');

  /// Recording started by itself.
  void showSkiTime(SkiTimes times) =>
      _call('skiTime', {'text': S.noticeSkiTimeStartedText(_clock(times.from), _clock(times.to))});

  /// Takes the place of [showSkiTime] while no positions come.
  void showNotRecording(RecordingIssue issue) => _call('notRecording', {
    'title': S.noticeNotRecording,
    'text': S.issueTitles[issue]!,
  });

  void clearSkiTime() => _call('clearSkiTime');

  void showMeet(MeetNotice? notice) => notice == null
      ? _call('clearMeet')
      : _call(notice.loud ? 'meet' : 'meetCancelled', {'title': notice.title, 'text': notice.text});

  void showMember(String memberId, MemberNoticeKind kind, MemberNotice? notice) =>
      _call(notice == null ? 'clearMember' : 'member', {
        'kind': kind.name,
        'member': memberId,
        if (notice != null) ...{
          'title': notice.title,
          'text': notice.text,
          'at': notice.at.millisecondsSinceEpoch,
        },
      });

  static String _clock(int minutes) =>
      const Fmt(Units.metric).time(DateTime(2026, 1, 1, 0, minutes));

  /// Only Android has them, and recording must not depend on them.
  void _call(String method, [Map<String, Object>? arguments]) =>
      unawaited(_channel.invokeMethod<void>(method, arguments).catchError((Object _) {}));
}
