import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../clock.dart';
import '../services.dart';
import '../settings/about_page.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../together/friend_status.dart';

/// One button for each number that reaches the rescue service from a place. The one
/// that works everywhere is first and larger.
class EmergencyCalls extends StatelessWidget {
  const EmergencyCalls({super.key, required this.at});

  /// Where the caller is, not who needs help: 140 only reaches the Austrian mountain
  /// rescue from within Austria. Null unless it is known now, since an old place may
  /// be in another country.
  final GeoPoint? at;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      for (final (i, number) in emergencyNumbers(at).indexed) _Call(number, first: i == 0),
    ],
  );
}

/// [EmergencyCalls] from where I am, as far as the phone tells without being asked
/// for anything. Until then there is the number that works everywhere.
class EmergencyCallsFromHere extends StatefulWidget {
  const EmergencyCallsFromHere({super.key});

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
  Widget build(BuildContext context) => EmergencyCalls(at: _here);
}

class _Call extends StatelessWidget {
  const _Call(this.number, {required this.first});

  final EmergencyNumber number;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fill = first ? c.danger : c.ink;
    final text = Theme.of(context).textTheme;
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: fill,
        foregroundColor: c.surface,
        padding: EdgeInsets.symmetric(vertical: first ? 22 : 12, horizontal: 18),
      ),
      onPressed: () =>
          openLink(context, 'tel:${number.number}', failed: S.callFailed(number.number)),
      child: Row(
        children: [
          Icon(Icons.call_rounded, size: first ? 38 : 28),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  S.call(number.number),
                  style: (first ? text.headlineMedium : text.titleLarge)!.copyWith(
                    color: c.surface,
                  ),
                ),
                Text(S.emergencyNumber(number), style: text.bodyMedium!.copyWith(color: c.surface)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
