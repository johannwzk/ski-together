import 'package:material_ui/material_ui.dart';

/// A main button that waits for its action and cannot be pressed twice.
class BusyButton extends StatefulWidget {
  const BusyButton({super.key, required this.label, required this.onPressed, this.quiet = false});

  final String label;
  final Future<void> Function()? onPressed;

  /// Only outlined, for one of several choices. On one line, like the one beside it.
  final bool quiet;

  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;

  Future<void> _press() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = _busy || widget.onPressed == null ? null : _press;
    final child = _busy
        ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 3))
        : widget.quiet
        ? FittedBox(child: Text(widget.label))
        : Text(widget.label, textAlign: TextAlign.center);
    return widget.quiet
        ? OutlinedButton(onPressed: onPressed, child: child)
        : FilledButton(onPressed: onPressed, child: child);
  }
}

/// The reason why something did not work, right above the button to press again.
class ErrorNote extends StatelessWidget {
  const ErrorNote(this.text, {super.key});

  final String? text;

  @override
  Widget build(BuildContext context) => text == null
      ? const SizedBox.shrink()
      : Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                Icon(Icons.error_outline_rounded, color: Theme.of(context).colorScheme.error),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text!,
                    style: Theme.of(context).textTheme.bodyMedium!
                        .copyWith(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              ],
            ),
          ),
        );
}
