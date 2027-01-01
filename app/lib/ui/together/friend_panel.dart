import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../clock.dart';
import '../common/height_reporter.dart';
import '../common/measure_text.dart';
import '../common/sheets.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'friend_header.dart';
import 'friend_status.dart';
import 'meet_here_sheet.dart';
import 'meeting.dart';
import 'member_sheet.dart';
import 'my_place.dart';
import 'my_times.dart';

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

class _FriendPanelState extends State<FriendPanel> with MyPlace, MyTimes {
  @override
  GeoPoint? get me => widget.me;

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    final now = FriendNow(
      widget.member,
      services.mapData,
      context.fmt,
      group: services.group.view.value.group,
    );
    final f = now.forecast!;
    final target = f.end ?? f.point;
    // Where they may turn off before; the end itself is on top already.
    final turnOffs = f.liftsAhead
        .where((l) => distanceM(l.lift.bottom, target) > 150)
        .take(3)
        .toList();
    unawaited(askMyTimes([target, for (final l in turnOffs) l.lift.bottom]));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HeightReporter(
          onHeight: widget.onFirstHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FriendHeader(
                now: now,
                onBack: widget.onBack,
                onMore: widget.admin ? () => showMember(context, widget.member.id) : null,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Target(
                      now: now,
                      place: target,
                      mine: myTimeTo(target),
                      theirs: f.arrival == null
                          ? null
                          : now.isDue
                          ? Measure(S.alreadyThere)
                          : context.fmt.minutesLeft(f.arrival!.difference(uiNow()), about: true),
                      me: myPlace,
                    ),
                    myAge(context),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                child: OutlinedButton.icon(
                  onPressed: () =>
                      showSkiSheet<void>(context, (_) => MeetHereSheet(at: target, me: widget.me)),
                  icon: const Icon(Icons.flag_outlined),
                  label: Text(S.meetThere),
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
              mine: myTimeTo(lift.bottom),
            ),
        ],
      ],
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
        if ((now.possibleAccident ? null : _condition) ?? now.guess case final condition?) ...[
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
            ['${shortName(name)} $theirs', if (mine != null) '${S.you} $mine'].join('  ·  '),
            style: text.bodyMedium!.copyWith(color: context.colors.soft),
          ),
        ],
      ),
    );
  }
}
