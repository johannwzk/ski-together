import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../app_api.dart';
import '../data/database.dart';
import 'permissions.dart';
import 'recorder_texts.dart';
import 'ski_times.dart';

/// The screens' side of the ski times.
class SkiTimesClient implements SkiTimesController {
  SkiTimesClient({
    required this.db,
    required this.alarm,
    required this.groupEnd,
    required this.onChanged,
    this.permissions = const RecordingPermissions(),
    this.now = DateTime.now,
  }) {
    refresh();
  }

  final AppDb db;
  final SkiTimesAlarm alarm;
  final DateTime? Function() groupEnd;
  final Future<void> Function() onChanged;
  final RecordingPermissions permissions;
  final DateTime Function() now;

  @override
  final ValueNotifier<SkiTimes?> times = ValueNotifier(null);

  @override
  final ValueNotifier<DateTime?> skipped = ValueNotifier(null);

  @override
  final ValueNotifier<bool> showDay = ValueNotifier(false);

  @override
  SkiTimes get suggestion {
    final today = now().toLocal();
    final week = DateTime(today.year, today.month, today.day + 6);
    final end = groupEnd()?.toLocal();
    return db.skiTimesLike(end != null && end.isAfter(today) ? end : week);
  }

  @override
  Future<void> save(SkiTimes? times) async {
    db.skiTimes = times;
    refresh();
    await onChanged();
  }

  @override
  Future<void> skipToday(bool skip) async {
    db.skippedDay = skip ? now() : null;
    refresh();
    await onChanged();
  }

  /// Tells the phone when to wake the recorder. Also at every start of the app and
  /// the end of a recording: the texts may be in another language, the last day may
  /// be over, and there may be nothing more to start today.
  void refresh() {
    final stored = db.skiTimes;
    final on = stored != null && !stored.isOver(now()) ? stored : null;
    times.value = on;
    skipped.value = db.skippedDay;
    unawaited(alarm.set(on, skipped: skipped.value));
  }

  @override
  Future<List<RecordingIssue>> missing() async => [
    for (final issue in await permissions.check())
      // It is on now, which says nothing about the days to come.
      if (issue != RecordingIssue.batterySaver) issue,
  ];
}

/// Lets Android wake the recorder (`SkiTimesAlarm.kt`).
class SkiTimesAlarm {
  const SkiTimesAlarm(this.startArguments);

  /// With which Android can start the recorder's service while no Dart runs.
  final Map<String, Object?> Function() startArguments;

  static const _channel = MethodChannel('skitogether/skiTimes');

  Future<void> set(SkiTimes? times, {DateTime? skipped}) async {
    await _channel.invokeMethod<void>(
      'set',
      times == null
          ? null
          : {
              'from': times.from,
              'to': times.to,
              'days': times.days.join(),
              'lastDay': dayName(times.lastDay),
              'skipped': skipped == null ? '' : dayName(skipped),
              'start': jsonEncode(startArguments()),
              'texts': noticeTexts(),
            },
    );
  }
}
