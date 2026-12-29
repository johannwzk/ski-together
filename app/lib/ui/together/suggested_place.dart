import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../common/busy_button.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'arrivals.dart';

/// Hour of the day. The map knows no closing times; many lifts stop at about four.
const _liftsMayClose = 15;

/// One good place, who is there when, and what speaks against it.
class SuggestedPlace extends StatelessWidget {
  const SuggestedPlace({
    super.key,
    required this.suggestion,
    required this.view,
    required this.best,
    required this.onPressed,
  });

  final MeetSuggestion suggestion;
  final GroupView view;
  final bool best;
  final Future<void> Function() onPressed;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // Long names need the whole width then.
    final largeText = MediaQuery.textScalerOf(context).scale(10) > 11.5;
    final name = Text(suggestion.label, style: text.titleMedium);
    final button = BusyButton(label: S.meetHere, onPressed: onPressed, quiet: !best);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.colors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (largeText)
            name
          else
            Row(
              children: [
                Expanded(child: name),
                const SizedBox(width: 12),
                button,
              ],
            ),
          const SizedBox(height: 12),
          Arrivals(
            view: view,
            seconds: {
              ...suggestion.arrivalSeconds,
              for (final id in suggestion.leftOut.keys) id: null,
            },
          ),
          for (final MapEntry(key: id, value: above) in suggestion.aboveLimitM.entries)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_beyond(context, id, above), style: text.bodySmall),
            ),
          if (suggestion.needsLift.isNotEmpty && uiNow().toLocal().hour >= _liftsMayClose)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_needsLift(suggestion.needsLift), style: text.bodySmall),
            ),
          if (largeText) Padding(padding: const EdgeInsets.only(top: 14), child: button),
        ],
      ),
    );
  }

  String _needsLift(Set<String> ids) {
    if (ids.length > 1) return S.meetNeedLift;
    return ids.single == view.myId ? S.meetNeedsLiftYou : S.meetNeedsLift(_name(ids.single));
  }

  String _name(String id) => view.group!.members.firstWhere((m) => m.id == id).name;

  /// Somebody has to ski something harder than they like.
  String _beyond(BuildContext context, String id, Map<Difficulty, double> above) {
    final hardest = above.keys.reduce((a, b) => a.index > b.index ? a : b);
    final distance = '${context.fmt.distance(above[hardest]!)}';
    final color = S.difficultyColors[hardest]!.toLowerCase();
    if (id == view.myId) return S.meetHardPisteYou(distance, color);
    return S.meetHardPiste(_name(id), distance, color);
  }
}
