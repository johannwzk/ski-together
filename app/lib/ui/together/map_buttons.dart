import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';

/// Round floating button on the map.
class MapButton extends StatelessWidget {
  const MapButton({super.key, required this.icon, required this.label, required this.onPressed});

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
          dimension: 58,
          child: Icon(icon, size: 28, color: context.colors.ink, semanticLabel: label),
        ),
      ),
    ),
  );
}
