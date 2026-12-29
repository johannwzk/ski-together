import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../clock.dart';
import '../common/avatar.dart';
import '../common/height_reporter.dart';
import '../common/measure_text.dart';
import '../common/sheets.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'friend_status.dart';
import 'friend_tile.dart';
import 'meet_here_sheet.dart';
import 'meeting.dart';
import 'member_sheet.dart';

/// One friend in the panel: where they get to and when, and how long it takes
/// me to get there too, so that it is plain who would have to wait.
class FriendPanel extends StatefulWidget {
  const FriendPanel({
    super.key,
    required this.member,
    required this.me,
    required this.admin,
    required this.onBack,
    required this.onFirstHeight,
  });

  final Member member;
  final GeoPoint? me;

  /// Whether I may look after the group.
  final bool admin;
  final VoidCallback onBack;
  final ValueChanged<double> onFirstHeight;

  @override
  State<FriendPanel> createState() => _FriendPanelState();
}

class _FriendPanelState extends State<FriendPanel> {
  /// How long I need to the places asked for last; null for no way there.
  Map<GeoPoint, double?> _myTimes = const {};
  DateTime? _asked;
  bool _busy = false;

  /// Positions wander a little, the way there stays the same.
  static const _samePlaceM = 80.0;
  static const _askAgainAfter = Duration(seconds: 30);

  GeoPoint? _known(GeoPoint place) => _myTimes.keys
      .where((p) => distanceM(p, place) < _samePlaceM)
      .fold(
        null,
        (best, p) => best == null || distanceM(p, place) < distanceM(best, place) ? p : best,
      );

  Future<void> _ask(List<GeoPoint> places) async {
    if (_busy || widget.me == null) return;
    final fresh = _asked != null && uiNow().difference(_asked!) < _askAgainAfter;
    if (fresh && places.every((p) => _known(p) != null)) return;
    _busy = true;
    _asked = uiNow();
    final times = await Meeting.of(context.services, widget.me, withAway: true).myTimes(places);
    _busy = false;
    if (mounted) setState(() => _myTimes = times);
  }

  /// "5 min" for me to a place; null while it is not known.
  Measure? _mine(GeoPoint place) {
    final known = _known(place);
    if (widget.me == null || known == null) return null;
    return switch (_myTimes[known]) {
      null => Measure.none,
      < 45 => const Measure(S.alreadyThere),
      final s => context.fmt.minutesLeft(Duration(seconds: s.round())),
    };
  }

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    final now = FriendNow(widget.member, services.mapData, context.fmt);
    final f = now.forecast!;
    final target = f.end ?? f.point;
    // Where they may turn off before; the end itself is on top already.
    final turnOffs = f.liftsAhead
        .where((l) => distanceM(l.lift.bottom, target) > 150)
        .take(3)
        .toList();
    unawaited(_ask([target, for (final l in turnOffs) l.lift.bottom]));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HeightReporter(
          onHeight: widget.onFirstHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(
                now: now,
                onBack: widget.onBack,
                onMore: widget.admin ? () => showMember(context, widget.member.id) : null,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
                child: _Target(
                  now: now,
                  place: target,
                  mine: _mine(target),
                  theirs: f.arrival == null
                      ? null
                      : now.isDue
                      ? const Measure(S.alreadyThere)
                      : context.fmt.minutesLeft(f.arrival!.difference(uiNow()), about: true),
                  me: widget.me,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                child: OutlinedButton.icon(
                  onPressed: () =>
                      showSkiSheet<void>(context, (_) => MeetHereSheet(at: target, me: widget.me)),
                  icon: const Icon(Icons.flag_outlined),
                  label: const Text(S.meetThere),
                ),
              ),
            ],
          ),
        ),
        if (turnOffs.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 2),
            child: Text(S.ifTheyTurnOff, style: Theme.of(context).textTheme.labelLarge),
          ),
          for (final (:lift, :arrival) in turnOffs)
            _TurnOff(
              place: S.liftBottom(liftTitle(lift)),
              name: widget.member.name,
              theirs: context.fmt.minutesLeft(arrival.difference(uiNow()), about: true),
              mine: _mine(lift.bottom),
            ),
        ],
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.now, required this.onBack, this.onMore});

  final FriendNow now;
  final VoidCallback onBack;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final member = now.member;
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 8, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: S.back,
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          const SizedBox(width: 4),
          Avatar(name: member.name, color: member.color, faded: member.away || now.isLost),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  member.name,
                  style: text.titleLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                FriendStatus(now),
                if (!now.isLost) FriendHint(now),
              ],
            ),
          ),
          if (onMore != null)
            IconButton(
              tooltip: S.more,
              onPressed: onMore,
              icon: const Icon(Icons.more_horiz_rounded),
            ),
        ],
      ),
    );
  }
}

/// The place, and both of us with the time to it.
class _Target extends StatelessWidget {
  const _Target({
    required this.now,
    required this.place,
    required this.theirs,
    required this.mine,
    required this.me,
  });

  final FriendNow now;
  final GeoPoint place;
  final Measure? theirs;
  final Measure? mine;
  final GeoPoint? me;

  /// The station people meet at, else the end of the piste, else what is close.
  String _name(BuildContext context) {
    final f = now.forecast!;
    final lift = f.piste == null ? null : f.endLifts.firstOrNull;
    if (lift != null) return S.liftBottom(liftTitle(lift));
    final map = context.services.mapData.view.value.map;
    return now.end ??
        placeName(map, place, pisteTitle, top: S.liftTop, bottom: S.liftBottom) ??
        S.lastPlace;
  }

  String? get _condition {
    final f = now.forecast!;
    if (f.arrival == null || now.isDue) return null;
    if (f.state == ForecastState.standing) return S.ifTheyGoOn;
    // The bottom of the piste itself needs no explaining.
    return f.endLifts.isEmpty || f.piste == null ? null : S.ifTheyStayOn(pisteTitle(f.piste!));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final fmt = context.fmt;
    final f = now.forecast!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_name(context), style: text.titleMedium),
        const SizedBox(height: 10),
        StatRow([
          if (theirs != null)
            Stat(
              now.isDue
                  ? S.since(shortName(now.member.name), fmt.time(f.arrival!))
                  : S.at(shortName(now.member.name), fmt.time(f.arrival!)),
              theirs!,
              size: 40,
            ),
          if (me != null) ...[
            Stat(S.you, mine ?? const Measure('…'), size: 40),
            if (theirs == null) Stat(S.distance, fmt.distance(distanceM(me!, place)), size: 40),
          ],
        ]),
        if (_condition case final condition?) ...[
          const SizedBox(height: 8),
          Text(condition, style: text.bodySmall),
        ],
      ],
    );
  }
}

/// A lift they may take instead, with both times.
class _TurnOff extends StatelessWidget {
  const _TurnOff({
    required this.place,
    required this.name,
    required this.theirs,
    required this.mine,
  });

  final String place;
  final String name;
  final Measure theirs;
  final Measure? mine;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 7, 20, 7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(place, style: text.titleSmall),
          Text(
            ['$name $theirs', if (mine != null) '${S.you} $mine'].join('  ·  '),
            style: text.bodyMedium!.copyWith(color: context.colors.soft),
          ),
        ],
      ),
    );
  }
}
