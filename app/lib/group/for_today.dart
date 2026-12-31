/// Whether a route or meeting point that was set or begins at [time] still counts [now]: until the
/// end of that day. Who agrees on something in the evening means the next day too.
bool isForToday(DateTime time, DateTime now) {
  final day = time.toLocal();
  if (now.isBefore(DateTime(day.year, day.month, day.day + 1))) return true;
  return day.hour >= _evening && now.difference(time) < const Duration(hours: 18);
}

const _evening = 17;
