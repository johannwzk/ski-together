import 'package:material_ui/material_ui.dart';

import '../strings.dart';
import '../theme/colors.dart';

/// Holds the main button of a page, always in the same place in reach of the thumb.
class BottomBar extends StatelessWidget {
  const BottomBar({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.colors.surface,
      border: Border(top: BorderSide(color: context.colors.line)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: child),
    ),
  );
}

/// For pages where every choice is saved at once: goes back like the arrow at the top.
class DoneBar extends StatelessWidget {
  const DoneBar({super.key});

  @override
  Widget build(BuildContext context) => BottomBar(
    child: FilledButton(
      onPressed: () => Navigator.maybePop(context),
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(66),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(18))),
        textStyle: Theme.of(context).textTheme.titleLarge,
      ),
      child: Text(S.done),
    ),
  );
}
