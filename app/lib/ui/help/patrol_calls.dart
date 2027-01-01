import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../clock.dart';
import '../common/section.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import 'patrol_sheet.dart';

/// Where somebody is or was, and when.
typedef Whereabouts = ({GeoPoint geo, DateTime time});

/// Whom to call there: what somebody typed in, and what this project knows. Nobody when it was
/// so long ago that they are likely to be somewhere else.
List<SkiPatrol> _patrolsFor(BuildContext context, Whereabouts place) {
  if (!_counts(place)) return const [];
  final patrols = context.services.patrols;
  return patrolsAt(place.geo, known: patrols.known.value.patrols, own: patrols.own.value);
}

bool _counts(Whereabouts place) => uiNow().difference(place.time) <= const Duration(hours: 12);

/// A [button] for the ski patrol that looks after a place, or for both where it could be either.
class PatrolCalls extends StatelessWidget {
  const PatrolCalls({super.key, required this.place, required this.button, this.warning});

  final Whereabouts place;
  final Widget Function(SkiPatrol patrol, {required bool own}) button;

  /// What to know about the [place] before calling.
  final String? warning;

  @override
  Widget build(BuildContext context) {
    final patrols = context.services.patrols;
    return ListenableBuilder(
      listenable: Listenable.merge([patrols.known, patrols.own]),
      builder: (context, _) {
        final found = _patrolsFor(context, place);
        if (found.isEmpty) return const SizedBox();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final p in found)
              Padding(
                padding: _above,
                child: button(p, own: patrols.own.value.contains(p)),
              ),
            if (warning case final text?)
              Padding(
                padding: _above,
                child: Text(text, style: Theme.of(context).textTheme.bodyLarge),
              ),
          ],
        );
      },
    );
  }

  static const _above = EdgeInsets.only(top: 10);
}

/// What there is to know about the numbers of [PatrolCalls], and the way to type one in. Nobody
/// needs this in a hurry, so it has its own place below. Outside of all ski areas it is empty.
class PatrolNotes extends StatefulWidget {
  const PatrolNotes({super.key, required this.place});

  final Whereabouts place;

  @override
  State<PatrolNotes> createState() => _PatrolNotesState();
}

class _PatrolNotesState extends State<PatrolNotes> {
  /// The area and what it was found with. Looking through the whole map for every position
  /// would be a waste.
  (GeoPoint, SkiMap, SkiPatrolList)? _foundWith;
  SkiPatrol? _area;

  static const _movedM = 50.0;

  SkiPatrol? _areaHere(SkiMap map, SkiPatrolList known) {
    final here = widget.place.geo;
    if (_foundWith case (final at, final m, final k)
        when identical(m, map) && identical(k, known) && distanceM(at, here) < _movedM) {
      return _area;
    }
    _foundWith = (here, map, known);
    return _area = patrolAreaAt(here, known: known.patrols, map: map);
  }

  @override
  Widget build(BuildContext context) {
    final services = context.services;
    final patrols = services.patrols;
    return ListenableBuilder(
      listenable: Listenable.merge([patrols.known, patrols.own, services.mapData.view]),
      builder: (context, _) {
        if (!_counts(widget.place)) return const SizedBox();
        final found = _patrolsFor(context, widget.place);
        final mine = found.where(patrols.own.value.contains).firstOrNull;
        final area = mine ?? _areaHere(services.mapData.view.value.map, patrols.known.value);
        if (found.isEmpty && area == null) return const SizedBox();
        // The oldest, so that nothing looks newer than it is.
        final seen = [for (final p in found) ?p.seen]
            .fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
        return Section(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (found.isNotEmpty)
                Text(
                  [
                    S.patrolHours,
                    if (seen != null) S.patrolSource('${S.monthTitle(seen.month)} ${seen.year}'),
                  ].join(' '),
                ),
              if (area != null)
                TextButton.icon(
                  icon: Icon(mine == null ? Icons.add_rounded : Icons.edit_outlined),
                  label: Text(
                    mine != null
                        ? S.patrolChange
                        : found.isNotEmpty
                        ? S.patrolOther
                        : S.patrolAdd,
                  ),
                  onPressed: () => showSkiSheet<void>(context, (_) => PatrolSheet(area)),
                ),
            ],
          ),
        );
      },
    );
  }
}
