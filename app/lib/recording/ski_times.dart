import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/database.dart';

const _key = 'skiTimes';
const _doneKey = 'skiTimes.done';
const _sessionKey = 'skiTimes.session';

/// The daily times at which recording starts and ends by itself.
///
/// Android wakes the recorder (`SkiTimesAlarm.kt`); whether there is something to
/// record is decided here, from the database, by whoever looks: the recorder when
/// it was woken and the screens while they are open.
extension SkiTimesDb on AppDb {
  SkiTimes? get skiTimes => switch (getJson(_key)) {
    {'lastDay': final String day} => skiTimesLike(DateTime.parse(day)),
    _ => null,
  };

  set skiTimes(SkiTimes? times) {
    final kept = times ?? skiTimesLike(DateTime(0));
    putJson(_key, {
      'from': kept.from,
      'to': kept.to,
      'days': kept.days.toList()..sort(),
      if (times != null) 'lastDay': dayName(times.lastDay),
    });
  }

  /// With the hours and weekdays used last, also while switched off.
  SkiTimes skiTimesLike(DateTime lastDay) => switch (getJson(_key)) {
    {'from': final int from, 'to': final int to} && final Map<Object?, Object?> kept => SkiTimes(
      from: from,
      to: to,
      days: (kept['days'] as List?)?.cast<int>().toSet() ?? SkiTimes.everyDay,
      lastDay: lastDay,
    ),
    _ => SkiTimes(lastDay: lastDay),
  };

  /// The day on which recording does not start by itself (any more).
  DateTime? get skippedDay => switch (getJson(_doneKey)) {
    final String day => DateTime.parse(day),
    _ => null,
  };

  set skippedDay(DateTime? day) => putJson(_doneKey, day == null ? null : dayName(day));

  /// Whether recording should start by itself at [now].
  bool skiTimeAt(DateTime now) {
    final times = skiTimes;
    return times != null && times.contains(now) && getJson(_doneKey) != dayName(now);
  }

  /// Not once more today, unless this was before the ski time began.
  void skiTimeDone(DateTime now) {
    final times = skiTimes;
    final local = now.toLocal();
    if (times != null && local.isBefore(_at(local, times.from))) return;
    skippedDay = now;
  }

  /// Opens the session that a ski time begins with. The phone and an open screen
  /// may both want to do that at the same moment.
  void startSkiTime(DateTime now) => transaction(() {
    if (openSession() != null) return;
    putJson(_sessionKey, createSession(name: dayName(now), start: now).id);
  });

  bool startedByItself(SessionRow session) => getJson(_sessionKey) == session.id;

  /// When the ski time that [session] was started for is over.
  DateTime? skiTimeEnd(SessionRow session) {
    final times = skiTimes;
    if (times == null || !startedByItself(session)) return null;
    return _at(session.start.toLocal(), times.to);
  }

  /// Ends a session that was left open. A day without skiing is not worth keeping
  /// when nobody asked for recording it.
  void finishLeftOpen(SessionRow session) {
    if (startedByItself(session) && !hasSkiing(segmentTrack(points(session.key)))) {
      deleteSession(session.id);
    } else {
      finishSession(session.key);
    }
  }
}

bool hasSkiing(List<Segment> segments) => segments.any((s) => s.kind != SegmentKind.rest);

/// The local day of [time], like 2026-12-30.
String dayName(DateTime time) {
  final local = time.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)}';
}

/// Not midnight plus a duration, which is an hour off when the clocks change.
DateTime _at(DateTime day, int minutes) => DateTime(day.year, day.month, day.day, 0, minutes);

extension SkiTimesDays on SkiTimes {
  /// Whether the last day has passed.
  bool isOver(DateTime now) => dayName(now).compareTo(dayName(lastDay)) > 0;

  bool contains(DateTime now) {
    final local = now.toLocal();
    return days.contains(local.weekday) &&
        !isOver(now) &&
        !local.isBefore(_at(local, from)) &&
        local.isBefore(_at(local, to));
  }
}
