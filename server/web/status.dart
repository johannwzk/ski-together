import 'package:ski_core/ski_core.dart';
import 'package:ski_together_server/src/texts.dart';

/// Positions older than this are shown grey, with their age, as in the app.
const oldAfter = Duration(minutes: 3);

/// The server forgets the place of somebody in the browser after this.
const placeLasts = Duration(minutes: 10);

/// How far the server's clock is ahead of this phone's, as every answer tells. The time an
/// answer takes changes a little each time, which must not make the shown times jump.
Duration clockGap(DateTime server, DateTime phone, Duration known) {
  final gap = server.difference(phone);
  return (gap - known).abs() < const Duration(seconds: 2) ? known : gap;
}

/// Whether the others see where [own] is. Only the server knows: it may have refused a place,
/// or not have got one.
bool isSeen(Member? own, DateTime now) {
  final place = own == null || own.paused ? null : own.position;
  return place != null && now.difference(place.time) < placeLasts;
}

/// What to show of one friend at one moment.
class FriendView {
  const FriendView({
    required this.member,
    required this.status,
    this.note,
    this.message,
    this.at,
    this.old = false,
    this.label = '',
  });

  final Member member;

  /// "Skiing piste 11, bottom in ~2 min".
  final String status;

  /// A second line when the first one needs explaining.
  final String? note;

  /// What they told the group last, null once it no longer counts.
  final GroupMessage? message;

  /// Where they probably are now, null when that is not known.
  final GeoPoint? at;
  final bool old;

  /// Under the circle on the map.
  final String label;
}

/// Those who call for help. It needs neither the ski map nor anybody else's data, so that
/// nothing wrong with those can hide a call.
List<FriendView> callersIn(Texts t, GroupState group, String ownId, DateTime now) => viewsOf(
  t,
  [
    for (final m in group.members)
      if (m.id != ownId && m.help != null) m,
  ],
  SkiMap.empty(),
  now,
);

/// Everybody in their order, also those of whom something cannot be worked out.
List<FriendView> viewsOf(Texts t, Iterable<Member> members, SkiMap map, DateTime now) => [
  for (final m in inOrder(members, now)) _viewOrLess(t, m, map, now),
];

FriendView _viewOrLess(Texts t, Member m, SkiMap map, DateTime now) {
  try {
    return viewOf(t, m, map, now);
  } catch (_) {
    final place = m.help == null ? m.position : null;
    final age = place == null ? Duration.zero : now.difference(place.time);
    return FriendView(
      member: m,
      status: m.help != null
          ? t.needsHelp(m.name)
          : place == null
          ? t.noPosition
          : t.lastSeen(span(age)),
      at: helpPlace(m)?.geo ?? place?.geo,
      old: m.help == null && age > oldAfter,
      label: m.name,
    );
  }
}

FriendView viewOf(Texts t, Member member, SkiMap map, DateTime now) {
  final p = member.position;
  final message = currentMessage(member, now);
  if (member.help case final help?) {
    final place = helpPlace(member);
    return FriendView(
      member: member,
      status: t.friendNeedsHelp(span(now.difference(help.at))),
      note: place == null
          ? t.helpWhereUnknown
          : [
              t.coordinates(place.geo.lat, place.geo.lon),
              if (place.accuracy case final metres?) t.accuracy('${metres.round()}\u00a0m'),
              if (_isOld(place.time, now)) t.lastSeen(span(now.difference(place.time))),
            ].join(', '),
      message: message,
      at: place?.geo,
      label: t.needsHelp(member.name),
    );
  }
  if (member.awaySince case final since?) {
    return FriendView(
      member: member,
      status: t.sittingOut(clock(since)),
      message: message,
      at: p?.geo,
      old: true,
      label: member.name,
    );
  }
  if (p == null || member.paused) {
    return FriendView(
      member: member,
      status: member.follower
          ? t.inBrowser
          : member.paused
          ? t.hidden
          : t.noPosition,
      message: message,
      old: true,
    );
  }

  final f = forecast(p, map, now);
  final old = f.age > oldAfter;
  final age = span(f.age);
  final doing = _doing(t, p, f, map, now);
  final guessed = f.state == ForecastState.estimated || f.state == ForecastState.due;
  final String status;
  String? note;
  if (doing == null) {
    status = old ? t.lastSeen(age) : t.seenJustNow;
  } else if (old && !guessed) {
    status = t.lastSeen(age);
    note = doing;
  } else {
    status = doing;
    if (f.age > const Duration(minutes: 1)) note = t.estimated(age);
  }
  return FriendView(
    member: member,
    status: status,
    note: note,
    message: message,
    at: f.point,
    old: old,
    label: old ? '${member.name}, ${t.ago(age)}' : member.name,
  );
}

bool _isOld(DateTime time, DateTime now) => now.difference(time) > oldAfter;

GroupMessage? currentMessage(Member member, DateTime now) {
  final message = member.message;
  return message == null || message.isOver(now) ? null : message;
}

/// Where somebody who has called for help is: the newest their phone has told, as in the app.
({GeoPoint geo, double? accuracy, DateTime time})? helpPlace(Member member) {
  final help = member.help;
  if (help == null) return null;
  final p = member.paused ? null : member.position;
  if (help.place case final place? when p == null || !p.time.isAfter(help.at)) {
    return (geo: place, accuracy: help.accuracy, time: help.at);
  }
  return p == null ? null : (geo: p.geo, accuracy: p.accuracy, time: p.time);
}

/// The numbers that reach the rescue service from [own], the place of the phone that calls:
/// whoever looks at this page may be in another country than the one who needs help.
List<EmergencyNumber> numbersFor(LivePosition? own, DateTime now) =>
    emergencyNumbers(_known(own, now)?.geo);

/// Whether 112 may be answered in another country than the one where [callers] are.
bool mayBeFar(LivePosition? own, Iterable<Member> callers, DateTime now) {
  final here = _known(own, now)?.geo;
  return callers.any((m) {
    final place = helpPlace(m)?.geo;
    return place != null && (here == null || distanceM(here, place) > 50000);
  });
}

/// Computers without GPS only guess the region they are in.
LivePosition? _known(LivePosition? own, DateTime now) =>
    own == null || _isOld(own.time, now) || (own.accuracy ?? 0) > 1000 ? null : own;

/// Those of [others] who have said that they are on their way since [caller] called.
List<Member> comingTo(Member caller, Iterable<Member> others, DateTime now) => [
  for (final m in others)
    // Also once the message itself is no longer shown.
    if (m.message case final message?
        when m.id != caller.id &&
            message.kind == MessageKind.onMyWay &&
            !message.at.isBefore(caller.help!.at))
      m,
];

/// People in the browser with nothing to show are named in one line, not in the list.
bool onlyWatches(Member m, DateTime now) =>
    m.follower && m.position == null && m.help == null && currentMessage(m, now) == null;

String? _doing(Texts t, LivePosition p, Forecast f, SkiMap map, DateTime now) {
  final activity = p.activity;
  final ids = [f.lift?.id ?? f.piste?.id, activity?.featureId];
  switch (activity?.kind) {
    case ActivityKind.lift:
      final lift = ids.map((id) => map.liftById[id]).nonNulls.firstOrNull;
      final name = lift == null ? activity!.featureName : lift.name ?? lift.ref;
      return '${t.onLift(name)}${_until(t, f, now, top: true)}';
    case ActivityKind.run:
      final piste = ids.map((id) => map.pisteById[id]).nonNulls.firstOrNull;
      final (:ref, :name) = piste == null
          ? _pisteNamed(activity!.featureName)
          : (ref: piste.ref, name: piste.name);
      if (f.state == ForecastState.standing) return t.standing(ref: ref, name: name);
      return '${t.skiing(ref: ref, name: name)}${_until(t, f, now, top: false)}';
    case ActivityKind.rest:
      final since = activity!.since;
      final long = since == null ? Duration.zero : now.difference(since);
      return t.takingBreak(long.inMinutes < 1 ? null : span(long));
    case ActivityKind.unknown || null:
      return null;
  }
}

String _until(Texts t, Forecast f, DateTime now, {required bool top}) {
  final arrival = f.arrival;
  if (arrival == null) return '';
  if (f.state == ForecastState.due) return ', ${t.shouldBeThere(top: top)}';
  final left = arrival.difference(now);
  if (left < const Duration(seconds: 30)) return ', ${t.almostThere(top: top)}';
  return ', ${t.arrival(span(left), top: top)}';
}

/// What the app of a friend calls the piste they are on, while the map is not here yet:
/// "Piste 11", "11" or a name.
({String? ref, String? name}) _pisteNamed(String? title) {
  final number = RegExp(r'^(?:Pist[ea] )?(\d+\w?)$').firstMatch(title ?? '')?[1];
  return number == null ? (ref: null, name: title) : (ref: number, name: null);
}

/// "12:40" where this phone is.
String clock(DateTime t) {
  final local = t.toLocal();
  return '${local.hour}:${'${local.minute}'.padLeft(2, '0')}';
}

/// "2 min", "1:05 h", never "0 min".
/// The number and its unit stay on one line.
String span(Duration d) {
  final minutes = (d.inSeconds / 60).round();
  if (minutes < 60) return '${minutes < 1 ? 1 : minutes}\u00a0min';
  return '${minutes ~/ 60}:${'${minutes % 60}'.padLeft(2, '0')}\u00a0h';
}

/// First letters of up to two words, as in the app.
String initialsOf(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '?';
  if (words.length == 1) return String.fromCharCodes(words.first.runes.take(2));
  return words.take(2).map((w) => String.fromCharCode(w.runes.first).toUpperCase()).join();
}

/// Whoever needs help first, then fresh positions, those who sit out last, otherwise by name.
List<Member> inOrder(Iterable<Member> members, DateTime now) {
  int rank(Member m) {
    final p = m.position;
    if (m.help != null) return -1;
    if (m.away) return 3;
    if (p == null) return 2;
    return now.difference(p.time) > oldAfter ? 1 : 0;
  }

  return members.toList()..sort((a, b) {
    final byRank = rank(a) - rank(b);
    return byRank != 0 ? byRank : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
}
