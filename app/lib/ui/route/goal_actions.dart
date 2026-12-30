import 'package:material_ui/material_ui.dart';

import 'route_strings.dart';

typedef PlaceMark = ({String label, IconData icon, VoidCallback onPressed});

/// What can be done with anything on the map: go there. The rest is smaller.
class GoalActions extends StatelessWidget {
  const GoalActions({super.key, required this.onRoute, this.onAdd, this.meet, this.mark});

  final VoidCallback onRoute;

  /// Goes on from the end of the route that is shown.
  final VoidCallback? onAdd;

  /// "Meet here", in a group.
  final Widget? meet;

  /// Saves or deletes a place of my own.
  final PlaceMark? mark;

  @override
  Widget build(BuildContext context) {
    void leaveFor(VoidCallback action) {
      Navigator.pop(context);
      action();
    }

    final others = [
      if (onAdd case final onAdd?)
        OutlinedButton(
          onPressed: () => leaveFor(onAdd),
          child: FittedBox(child: Text(RouteS.addHere)),
        ),
      ?meet,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        FilledButton.icon(
          onPressed: () => leaveFor(onRoute),
          icon: const Icon(Icons.directions_rounded),
          label: Text(RouteS.here),
        ),
        if (others.isNotEmpty)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 12,
            children: [for (final button in others) Expanded(child: button)],
          ),
        if (mark case final mark?)
          TextButton.icon(
            onPressed: () => leaveFor(mark.onPressed),
            icon: Icon(mark.icon),
            label: Text(mark.label),
          ),
      ],
    );
  }
}
