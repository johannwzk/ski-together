import 'protocol.dart';

/// Whether a route or meeting point that was set or begins at [time] still counts [now]: until the
/// end of that day. Who agrees on something in the evening means the next day too.
bool isForToday(DateTime time, DateTime now) {
  final day = time.toLocal();
  if (now.isBefore(DateTime(day.year, day.month, day.day + 1))) return true;
  return day.hour >= _evening && now.difference(time) < const Duration(hours: 18);
}

const _evening = 17;

/// The server ends neither meeting points nor routes, so whoever shows them does.
extension OfToday on GroupState {
  /// The meeting point, unless it is yesterday's.
  MeetPoint? meetToday(DateTime now) => switch (meet) {
    final meet? when isForToday(meet.at ?? meet.setAt, now) => meet,
    _ => null,
  };

  /// The same for the route.
  SharedRoute? routeToday(DateTime now) => switch (route) {
    final route? when isForToday(route.startAt ?? route.setAt, now) => route,
    _ => null,
  };
}
