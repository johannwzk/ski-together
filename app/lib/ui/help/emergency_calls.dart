import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../clock.dart';
import '../services.dart';
import '../settings/about_page.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../together/friend_status.dart';
import 'patrol_calls.dart';

/// One button for each number that reaches the rescue service from a place. The one
/// that works everywhere is first and larger, then comes the ski patrol.
///
/// A button only opens the phone's dialler with the number in it. Calling is up to the person.
class EmergencyCalls extends StatelessWidget {
  const EmergencyCalls({super.key, required this.at, this.patrol, this.patrolWarning});

  /// Where the caller is, not who needs help: 140 only reaches the Austrian mountain
  /// rescue from within Austria. Null unless it is known now, since an old place may
  /// be in another country.
  final GeoPoint? at;

  /// Where help is needed. It may be from a while ago, since the button names the area.
  final Whereabouts? patrol;

  /// As in [PatrolCalls].
  final String? patrolWarning;

  @override
  Widget build(BuildContext context) {
    final [first, ...others] = emergencyNumbers(at);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Call(
          title: S.call(first.number),
          text: S.emergencyNumber(first),
          dial: first.number,
          first: true,
        ),
        if (patrol case final place?)
          PatrolCalls(
            place: place,
            warning: patrolWarning,
            button: (p, {required own}) => _Call(
              title: p.number!,
              text: own ? S.skiPatrolOwn(p.name) : S.skiPatrol(p.name),
              dial: p.dial!,
              named: true,
            ),
          ),
        for (final n in others)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _Call(title: S.call(n.number), text: S.emergencyNumber(n), dial: n.number),
          ),
      ],
    );
  }
}

/// [EmergencyCalls] from where I am, as far as the phone tells without being asked
/// for anything. Until then there is the number that works everywhere.
class EmergencyCallsFromHere extends StatefulWidget {
  const EmergencyCallsFromHere({super.key, this.patrol});

  /// As in [EmergencyCalls]: the friend's place, not mine.
  final Whereabouts? patrol;

  @override
  State<EmergencyCallsFromHere> createState() => _EmergencyCallsFromHereState();
}

class _EmergencyCallsFromHereState extends State<EmergencyCallsFromHere> {
  late final StreamSubscription<TrackPoint> _fixes;
  GeoPoint? _here;

  @override
  void initState() {
    super.initState();
    final services = context.getInheritedWidgetOfExactType<Services>()!.services;
    _fixes = services.recorder.locate().listen((fix) {
      // It has to be new when it comes. A phone that lies still may send no other.
      final current = uiNow().difference(fix.time) < oldAfter;
      setState(() => _here = current ? fix.geo : null);
    });
  }

  @override
  void dispose() {
    unawaited(_fixes.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => EmergencyCalls(at: _here, patrol: widget.patrol);
}

class _Call extends StatelessWidget {
  const _Call({
    required this.title,
    required this.text,
    required this.dial,
    this.first = false,
    this.named = false,
  });

  final String title;
  final String text;
  final String dial;
  final bool first;

  /// Whether [text] says who answers, and so comes before the number.
  final bool named;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final theme = Theme.of(context).textTheme;
    final number = Text(
      title,
      style:
          (first
                  ? theme.headlineMedium
                  : named
                  ? theme.headlineSmall
                  : theme.titleLarge)!
              .copyWith(color: c.surface),
    );
    final who = Text(
      text,
      style: (named ? theme.titleMedium : theme.bodyMedium)!.copyWith(color: c.surface),
    );
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: first ? c.danger : c.ink,
        foregroundColor: c.surface,
        padding: EdgeInsets.symmetric(
          vertical: first
              ? 22
              : named
              ? 16
              : 12,
          horizontal: 18,
        ),
      ),
      onPressed: () => openLink(context, 'tel:$dial', failed: S.callFailed(title)),
      child: Row(
        children: [
          Icon(Icons.call_rounded, size: first ? 38 : 28),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: named ? [who, number] : [number, who],
            ),
          ),
        ],
      ),
    );
  }
}
