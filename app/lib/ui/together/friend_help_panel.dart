import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../clock.dart';
import '../common/busy_button.dart';
import '../common/height_reporter.dart';
import '../common/measure_text.dart';
import '../format.dart';
import '../help/emergency_calls.dart';
import '../help/on_the_way.dart';
import '../help/position_text.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'friend_header.dart';
import 'friend_status.dart';
import 'meeting.dart';
import 'member_sheet.dart';
import 'my_place.dart';
import 'my_times.dart';
import 'tell_errors.dart';

/// A friend who has called for help: where they are, how fast I am there, and
/// all it takes to call the rescue service for them.
class FriendHelpPanel extends StatefulWidget {
  const FriendHelpPanel({
    super.key,
    required this.member,
    required this.me,
    required this.admin,
    required this.onBack,
    required this.onFirstHeight,
  });

  /// With a [Member.help].
  final Member member;
  final GeoPoint? me;
  final bool admin;
  final VoidCallback onBack;
  final ValueChanged<double> onFirstHeight;

  @override
  State<FriendHelpPanel> createState() => _FriendHelpPanelState();
}

class _FriendHelpPanelState extends State<FriendHelpPanel> with MyPlace, MyTimes {
  @override
  GeoPoint? get me => widget.me;

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    final view = services.group.view.value;
    final since = widget.member.help!.at;
    final place = helpPlace(widget.member);
    if (place != null) unawaited(askMyTimes([place.geo]));
    final old = place == null || uiNow().difference(place.time) > oldAfter;
    final coming = onMyWay(view.others.where((m) => m.id != widget.member.id), since);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HeightReporter(
          onHeight: widget.onFirstHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FriendHeader(
                now: FriendNow(widget.member, services.mapData, context.fmt),
                onBack: widget.onBack,
                onMore: widget.admin ? () => showMember(context, widget.member.id) : null,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                child: saysOnMyWay(view.me, since)
                    ? const _Coming()
                    : BusyButton(
                        label: S.messages[MessageKind.onMyWay]!,
                        onPressed: () => tellErrors(
                          context,
                          () => services.group.sendMessage(MessageKind.onMyWay),
                        ),
                      ),
              ),
              if (place != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _WayThere(to: place.geo, me: myPlace, mine: myTimeTo(place.geo)),
                      myAge(context),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              if (coming.isNotEmpty) OnTheWay(coming),
              _where(context, place, old: old),
              EmergencyCallsFromHere(
                patrol: place == null ? null : (geo: place.geo, time: place.time),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _where(
    BuildContext context,
    ({GeoPoint geo, double? accuracy, DateTime time})? place, {
    required bool old,
  }) {
    final text = Theme.of(context).textTheme;
    if (place == null) return Text(S.helpWhereUnknown, style: text.bodyLarge);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(S.helpWhere, style: text.titleMedium),
        const SizedBox(height: 6),
        PositionText(
          place.geo,
          ele: place.geo.ele,
          accuracy: place.accuracy,
          warning: old ? S.seen(context.fmt.ago(place.time)) : null,
        ),
      ],
    );
  }
}

/// The name of the place, my time to it and how far it is.
class _WayThere extends StatelessWidget {
  const _WayThere({required this.to, required this.me, required this.mine});

  final GeoPoint to;
  final GeoPoint? me;
  final Measure? mine;

  @override
  Widget build(BuildContext context) {
    final map = context.services.mapData.view.value.map;
    final name = placeName(map, to, pisteTitle, top: S.liftTop, bottom: S.liftBottom);
    final from = me;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        if (name != null) Text(name, style: Theme.of(context).textTheme.titleMedium),
        if (from != null)
          StatRow([
            Stat(S.you, mine ?? const Measure('…'), size: 40),
            Stat(S.distance, context.fmt.distance(distanceM(from, to)), size: 40),
          ]),
      ],
    );
  }
}

/// The friends know that I am coming.
class _Coming extends StatelessWidget {
  const _Coming();

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(Icons.check_circle_rounded, color: context.colors.ink, size: 28),
      const SizedBox(width: 12),
      Expanded(child: Text(S.youAreOnYourWay, style: Theme.of(context).textTheme.bodyLarge)),
    ],
  );
}
