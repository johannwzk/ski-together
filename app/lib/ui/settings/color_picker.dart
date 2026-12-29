import 'package:material_ui/material_ui.dart';

import '../strings.dart';
import '../theme/colors.dart';

/// The colour of one's circle on everybody's map.
class ColorPicker extends StatelessWidget {
  const ColorPicker({super.key, required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    // Two even rows of four.
    constraints: const BoxConstraints(maxWidth: 4 * 52 + 3 * 18),
    child: Wrap(
      spacing: 18,
      runSpacing: 14,
      children: [
        for (final (i, rgb) in memberColors.indexed)
          Semantics(
            label: S.colorNumber(i + 1),
            button: true,
            selected: rgb == value,
            child: InkResponse(
              onTap: () => onChanged(rgb),
              radius: 32,
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: memberColor(rgb),
                  shape: BoxShape.circle,
                  border: rgb == value
                      ? Border.all(
                          color: context.colors.ink,
                          width: 4,
                          strokeAlign: BorderSide.strokeAlignOutside,
                        )
                      : null,
                ),
                child: rgb == value
                    ? Icon(Icons.check_rounded, size: 30, color: inkOn(memberColor(rgb)))
                    : null,
              ),
            ),
          ),
      ],
    ),
  );
}
