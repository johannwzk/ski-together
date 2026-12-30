import 'package:ski_core/ski_core.dart';

import 'route_mark.dart';
import 'route_strings.dart';

/// One thing to do on a route: a lift, a piste, a longer walk or a place to get to.
class RouteRow {
  RouteRow._(
    this.title,
    this.startM, {
    this.lift,
    this.piste,
    this.down = false,
    this.isPlace = false,
  }) : endM = startM;

  final String title;
  final Lift? lift;
  final Piste? piste;

  /// Riding [lift] down.
  final bool down;
  final bool isPlace;

  final double startM;
  double endM;

  /// The last metres to a place beside the pistes, 0 when there are only a few.
  double walkM = 0;
  final line = <GeoPoint>[];

  /// What the time in the list is about: a lift begins, a place is arrived at.
  double get timeM => isPlace ? endM : startM;

  void _go(RoutePart part) {
    line.addAll(part.line);
    endM += lineLengthM(part.line);
  }
}

/// A shorter piece of piste on the way is not worth a line of its own.
const _leastM = 200.0;

/// Turn by turn, also what nobody has picked. Many pistes are mapped in
/// sections; for people skiing them they are one.
List<RouteRow> routeRows(RouteTrack track) {
  final rows = <RouteRow>[];

  /// Opens a line unless the last one goes on.
  RouteRow rowOf({Lift? lift, Piste? piste, bool down = false, required double at}) {
    final walks = lift == null && piste == null;
    final title = walks ? RouteS.walk : stepTitle(lift: lift, piste: piste, down: down);
    final last = rows.lastOrNull;
    if (last != null && last.title == title && last.lift == null && lift == null && !last.isPlace) {
      if (walks || _nameOf(piste).isNotEmpty || identical(piste, last.piste)) return last;
    }
    final row = RouteRow._(title, at, lift: lift, piste: piste, down: down);
    rows.add(row);
    return row;
  }

  for (final (i, step) in track.plan.steps.indexed) {
    final way = _pieces(step.way);
    var metres = track.stepStartM(i);
    final short = <RoutePart>[];
    void addShort(RouteRow row) => short
      ..forEach(row._go)
      ..clear();

    for (final piece in way) {
      final part = piece.first;
      if (part.lift == null && piece.fold(0.0, (sum, p) => sum + lineLengthM(p.line)) < _leastM) {
        // Belongs to what comes before it, or at the very start to what follows.
        rows.isEmpty ? short.addAll(piece) : piece.forEach(rows.last._go);
      } else {
        final row = rowOf(lift: part.lift, piste: part.piste, at: metres);
        addShort(row);
        piece.forEach(row._go);
      }
      metres = rows.lastOrNull?.endM ?? metres;
    }
    if (step.isPlace) {
      final row = RouteRow._(step.title, metres, isPlace: true)..walkM = step.remainingM;
      addShort(row);
      step.ride.forEach(row._go);
      rows.add(row);
    } else {
      final row = rowOf(lift: step.lift, piste: step.piste, down: step.down, at: metres);
      addShort(row);
      step.ride.forEach(row._go);
    }
  }
  return rows;
}

/// Sections of the same piste next to each other.
List<List<RoutePart>> _pieces(List<RoutePart> way) {
  final pieces = <List<RoutePart>>[];
  for (final part in way) {
    if (part.line.isEmpty) continue;
    final last = pieces.lastOrNull?.last;
    final same =
        last != null &&
        last.lift == null &&
        part.lift == null &&
        _nameOf(last.piste) == _nameOf(part.piste);
    same ? pieces.last.add(part) : pieces.add([part]);
  }
  return pieces;
}

String _nameOf(Piste? piste) => piste?.name ?? piste?.ref ?? '';
