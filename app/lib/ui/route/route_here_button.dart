import 'package:material_ui/material_ui.dart';

import 'route_strings.dart';

/// "Route here" in the sheet of a hut, lift or piste.
class RouteHereButton extends StatelessWidget {
  const RouteHereButton({super.key, required this.onPressed, this.main = false});

  final VoidCallback onPressed;

  /// Whether nothing else in the sheet matters more.
  final bool main;

  @override
  Widget build(BuildContext context) {
    const icon = Icon(Icons.directions_rounded);
    final label = Text(RouteS.here);
    return main
        ? FilledButton.icon(onPressed: onPressed, icon: icon, label: label)
        : OutlinedButton.icon(onPressed: onPressed, icon: icon, label: label);
  }
}
