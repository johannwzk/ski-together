import 'package:ski_core/ski_core.dart';

/// Positions older than this are shown grey, with their age, as in the app.
const oldAfter = Duration(minutes: 3);

/// What to show of one friend at one moment.
class FriendView {
  const FriendView({
    required this.member,
    required this.status,
    this.note,
    this.at,
    this.old = false,
    this.label = '',
  });

  final Member member;

  /// "Skiing piste 11, bottom in ~2 min".
  final String status;

  /// A second line when the first one needs explaining.
  final String? note;

  /// Where they probably are now, null when that is not known.
  final GeoPoint? at;
  final bool old;

  /// Under the circle on the map.
  final String label;
}

FriendView viewOf(Member member, SkiMap map, DateTime now) {
  final p = member.position;
  if (member.awaySince case final since?) {
    return FriendView(
      member: member,
      status: 'Sitting out since ${clock(since)}',
      at: p?.geo,
      old: true,
      label: member.name,
    );
  }
  if (member.paused) return FriendView(member: member, status: 'Sharing paused', old: true);
  if (p == null) return FriendView(member: member, status: 'No position yet', old: true);

  final f = forecast(p, map, now);
  final old = f.age > oldAfter;
  final ago = '${span(f.age)} ago';
  final doing = _doing(p, f, map, now);
  final guessed = f.state == ForecastState.estimated || f.state == ForecastState.due;
  final String status;
  String? note;
  if (doing == null) {
    status = old ? 'Last seen $ago' : 'Seen just now';
  } else if (old && !guessed) {
    status = 'Last seen $ago';
    note = doing;
  } else {
    status = doing;
    if (f.age > const Duration(minutes: 1)) note = 'Estimated, last seen $ago';
  }
  return FriendView(
    member: member,
    status: status,
    note: note,
    at: f.point,
    old: old,
    label: old ? '${member.name}, $ago' : member.name,
  );
}

String? _doing(LivePosition p, Forecast f, SkiMap map, DateTime now) {
  final activity = p.activity;
  final name =
      _title(map, f.lift?.id ?? f.piste?.id) ??
      _title(map, activity?.featureId) ??
      activity?.featureName;
  final where = name == null || !name.startsWith('Piste ') ? name : 'p${name.substring(1)}';
  switch (activity?.kind) {
    case ActivityKind.lift:
      final on = where == null ? 'On a lift' : 'On $where';
      return '$on${_until(f, now, 'at the top', 'top')}';
    case ActivityKind.run:
      if (f.state == ForecastState.standing) return 'Standing on ${where ?? 'the slope'}';
      final skiing = where == null ? 'Skiing off piste' : 'Skiing $where';
      return '$skiing${_until(f, now, 'at the bottom', 'bottom')}';
    case ActivityKind.rest:
      final since = activity!.since;
      final long = since == null ? Duration.zero : now.difference(since);
      return long.inMinutes < 1 ? 'Taking a break' : 'Taking a break for ${span(long)}';
    case ActivityKind.unknown || null:
      return null;
  }
}

String _until(Forecast f, DateTime now, String there, String end) {
  final arrival = f.arrival;
  if (arrival == null) return '';
  if (f.state == ForecastState.due) return ', should be $there by now';
  final left = arrival.difference(now);
  if (left < const Duration(seconds: 30)) return ', almost $there';
  return ', $end in ~${span(left)}';
}

String? _title(SkiMap map, String? id) {
  final lift = map.liftById[id];
  if (lift != null) return lift.name ?? lift.ref;
  final piste = map.pisteById[id];
  if (piste == null) return null;
  return piste.ref != null ? 'Piste ${piste.ref}' : piste.name;
}

/// "12:40" where this phone is.
String clock(DateTime t) {
  final local = t.toLocal();
  return '${local.hour}:${'${local.minute}'.padLeft(2, '0')}';
}

/// "2 min", "1:05 h", never "0 min".
String span(Duration d) {
  final minutes = (d.inSeconds / 60).round();
  if (minutes < 60) return '${minutes < 1 ? 1 : minutes} min';
  return '${minutes ~/ 60}:${'${minutes % 60}'.padLeft(2, '0')} h';
}

/// First letters of up to two words, as in the app.
String initialsOf(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '?';
  if (words.length == 1) return String.fromCharCodes(words.first.runes.take(2));
  return words.take(2).map((w) => String.fromCharCode(w.runes.first).toUpperCase()).join();
}

/// Fresh positions first, those who sit out last, otherwise by name.
List<Member> inOrder(Iterable<Member> members, DateTime now) {
  int rank(Member m) {
    final p = m.position;
    if (m.away) return 3;
    if (p == null) return 2;
    return now.difference(p.time) > oldAfter ? 1 : 0;
  }

  return members.toList()..sort((a, b) {
    final byRank = rank(a) - rank(b);
    return byRank != 0 ? byRank : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
}
