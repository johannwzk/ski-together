import 'package:material_ui/material_ui.dart';

/// A small label above a field. It stays readable while the field is filled.
class Labeled extends StatelessWidget {
  const Labeled(this.label, {super.key, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 6),
      child,
    ],
  );
}
