import 'package:material_ui/material_ui.dart';

/// A short text that gets smaller before it is cut off, for long words and large text.
class OneLine extends StatelessWidget {
  const OneLine(this.text, {super.key, this.style, this.alignment = Alignment.center});

  final String text;
  final TextStyle? style;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: alignment,
    child: Text(text, style: style, maxLines: 1, softWrap: false),
  );
}
