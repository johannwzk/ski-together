import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';

/// Round floating button on the map.
class MapButton extends StatelessWidget {
  const MapButton({super.key, required this.icon, required this.label, required this.onPressed});

  static const size = 58.0;

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Material(
      color: context.colors.surface,
      elevation: 3,
      shadowColor: Colors.black54,
      shape: CircleBorder(side: BorderSide(color: context.colors.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox.square(
          dimension: size,
          child: Icon(icon, size: 28, color: context.colors.ink, semanticLabel: label),
        ),
      ),
    ),
  );
}

/// One above the other; on a low screen the top one moves beside the lowest.
class MapButtons extends StatelessWidget {
  const MapButtons({super.key, required this.height, required this.children});

  final double height;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: math.max(height, MapButton.size)),
    child: Wrap(
      direction: Axis.vertical,
      verticalDirection: VerticalDirection.up,
      textDirection: TextDirection.rtl,
      spacing: 12,
      runSpacing: 12,
      children: children.reversed.toList(),
    ),
  );
}
