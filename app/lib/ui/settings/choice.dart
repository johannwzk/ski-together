import 'package:material_ui/material_ui.dart';

import '../common/one_line.dart';
import '../theme/colors.dart';

/// What a choice is about.
class ChoiceLabel extends StatelessWidget {
  const ChoiceLabel(this.title, {super.key, this.text});

  final String title;
  final String? text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleSmall),
        if (text != null) Text(text!, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );
}

/// A few options side by side.
class Choice<T extends Object> extends StatelessWidget {
  const Choice({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.icon,
  });

  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;
  final Widget Function(T)? icon;

  @override
  Widget build(BuildContext context) => SegmentedButton<T>(
    showSelectedIcon: false,
    style: icon == null
        ? null
        : const ButtonStyle(
            padding: WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 12, horizontal: 6)),
          ),
    segments: [
      for (final MapEntry(:key, value: label) in options.entries)
        ButtonSegment(
          value: key,
          label: icon == null
              ? OneLine(label)
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 5,
                  children: [
                    // The ring keeps a black mark visible on the dark selection.
                    DecoratedBox(
                      decoration: ShapeDecoration(
                        shape: CircleBorder(
                          side: BorderSide(
                            color: key == value ? context.colors.surface : Colors.transparent,
                            width: 2,
                            strokeAlign: BorderSide.strokeAlignOutside,
                          ),
                        ),
                      ),
                      child: icon!(key),
                    ),
                    OneLine(label),
                  ],
                ),
        ),
    ],
    selected: {if (options.containsKey(value)) value},
    emptySelectionAllowed: true,
    onSelectionChanged: (s) => s.isEmpty ? null : onChanged(s.first),
  );
}
