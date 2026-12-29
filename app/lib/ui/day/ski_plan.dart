import 'package:material_ui/material_ui.dart' show DateUtils;

import '../../app_api.dart';

/// What the ski times mean at [now], in local time.
class SkiPlan {
  SkiPlan(this.times, {required DateTime now, DateTime? skipped, this.missing = const []})
    : now = now.toLocal(),
      _skipped = skipped?.toLocal();

  final SkiTimes times;
  final DateTime now;
  final DateTime? _skipped;

  /// See [SkiTimesController.missing].
  final List<RecordingIssue> missing;

  bool _isSkiDay(DateTime day) =>
      times.days.contains(day.weekday) &&
      !DateUtils.dateOnly(day).isAfter(DateUtils.dateOnly(times.lastDay.toLocal()));

  /// Today is a ski day and still to begin.
  bool get ahead => _isSkiDay(now) && now.hour * 60 + now.minute < times.from;

  bool get skippedToday => DateUtils.isSameDay(_skipped, now);

  /// Without the notifications, which do not keep it from starting.
  bool get canStart => missing.every((i) => i == RecordingIssue.notificationPermission);

  /// Whether the phone at least asks for a tap when it cannot start.
  bool get canAsk => !missing.contains(RecordingIssue.notificationPermission);

  /// The first ski day after today; null when the last one is over.
  DateTime? get next => [
    for (var i = 1; i <= 7; i++) DateUtils.addDaysToDate(now, i),
  ].where(_isSkiDay).firstOrNull;

  bool get nextIsTomorrow => DateUtils.isSameDay(next, DateUtils.addDaysToDate(now, 1));
}
