import 'package:material_ui/material_ui.dart';

import '../common/one_line.dart';
import '../strings.dart';
import '../theme/colors.dart';

/// The days of the week, each of them on or off. The last one stays on.
class DayPicker extends StatelessWidget {
  const DayPicker({super.key, required this.days, required this.onChanged});

  final Set<int> days;
  final ValueChanged<Set<int>> onChanged;

  void _toggle(int day) {
    final changed = days.contains(day) ? days.difference({day}) : {...days, day};
    if (changed.isNotEmpty) onChanged(changed);
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (var day = 1; day <= 7; day++)
        Expanded(
          child: _Day(day, on: days.contains(day), onTap: () => _toggle(day)),
        ),
    ],
  );
}

class _Day extends StatelessWidget {
  const _Day(this.day, {required this.on, required this.onTap});

  final int day;
  final bool on;
  final VoidCallback onTap;

  static const _corners = BorderRadius.all(Radius.circular(12));

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: S.weekdayNames[day - 1],
      toggled: on,
      onTap: onTap,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Material(
          color: on ? c.ink : c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: _corners,
            side: BorderSide(color: on ? c.ink : c.soft, width: 1.5),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              height: 54,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: OneLine(
                S.weekdays[day - 1],
                style: Theme.of(
                  context,
                ).textTheme.titleSmall!.copyWith(color: on ? c.surface : c.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
