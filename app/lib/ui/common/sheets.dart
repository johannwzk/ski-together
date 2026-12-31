import 'package:material_ui/material_ui.dart';

import '../strings.dart';

/// Opens a bottom sheet that grows with its content and stays above the keyboard.
/// With [dimmed] false the map behind it stays visible.
Future<T?> showSkiSheet<T>(
  BuildContext context,
  WidgetBuilder builder, {
  bool dimmed = true,
  double minHeight = 0,
  double maxHeight = double.infinity,
}) => showModalBottomSheet<T>(
  context: context,
  constraints: BoxConstraints(minHeight: minHeight, maxHeight: maxHeight),
  barrierColor: dimmed ? null : Colors.transparent,
  elevation: dimmed ? null : 12,
  // Without the dimming, a dark sheet on the dark panel needs an edge.
  shape: dimmed
      ? null
      : RoundedRectangleBorder(
          side: BorderSide(color: Theme.of(context).colorScheme.outline, width: 1.5),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
  isScrollControlled: true,
  useSafeArea: true,
  builder: (context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: builder(context),
      ),
    ),
  ),
);

/// Title and optional explanation at the top of a sheet.
class SheetHeader extends StatelessWidget {
  const SheetHeader(this.title, {super.key, this.text, this.leading, this.trailing});

  final String title;
  final String? text;
  final Widget? leading;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 14)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text(title, style: theme.headlineSmall)),
                if (text != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    text!,
                    style: theme.bodyMedium!.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Asks once more. The likely answer is the large one on top: to go on, or for
/// something [dangerous] to leave things as they are.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
  required String keep,
  bool dangerous = false,
}) async =>
    await showSkiSheet<bool>(context, (context) {
      final scheme = Theme.of(context).colorScheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(title, text: text),
          FilledButton(
            onPressed: () => Navigator.pop(context, !dangerous),
            style: FilledButton.styleFrom(minimumSize: const Size(64, 64)),
            child: Text(dangerous ? keep : action),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => Navigator.pop(context, dangerous),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(64, 64),
              foregroundColor: dangerous ? scheme.error : null,
              side: dangerous ? BorderSide(color: scheme.error, width: 1.5) : null,
            ),
            child: Text(dangerous ? action : keep),
          ),
        ],
      );
    }) ??
    false;

void showMessage(BuildContext context, String text, {VoidCallback? undo, SnackBarAction? action}) {
  final button = undo == null ? action : SnackBarAction(label: S.undo, onPressed: undo);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        persist: false,
        duration: Duration(seconds: button == null ? 4 : 8),
        action: button,
      ),
    );
}
