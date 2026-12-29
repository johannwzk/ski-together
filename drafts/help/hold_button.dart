import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';

/// Only answers to a finger that stays on it, so that no pocket presses it.
class HoldButton extends StatefulWidget {
  const HoldButton({super.key, required this.label, required this.color, required this.onHeld});

  final String label;
  final Color color;
  final VoidCallback onHeld;

  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton> with SingleTickerProviderStateMixin {
  late final _held = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
    reverseDuration: const Duration(milliseconds: 200),
  )..addStatusListener((status) {
      if (status != AnimationStatus.completed) return;
      widget.onHeld();
      _held.reset();
    });

  @override
  void dispose() {
    _held.dispose();
    super.dispose();
  }

  void _letGo() {
    if (_held.isAnimating) _held.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleLarge!;
    Widget label(Color ink) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      child: Center(
        child: Text(widget.label, textAlign: TextAlign.center, style: style.copyWith(color: ink)),
      ),
    );
    return Semantics(
      button: true,
      label: widget.label,
      onLongPress: widget.onHeld,
      excludeSemantics: true,
      child: Listener(
        onPointerDown: (_) => _held.forward(),
        onPointerUp: (_) => _letGo(),
        onPointerCancel: (_) => _letGo(),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: widget.color, width: 2),
            borderRadius: BorderRadius.circular(18),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AnimatedBuilder(
              animation: _held,
              // The colour fills the button, the words change theirs where it is.
              builder: (context, _) => Stack(
                children: [
                  label(widget.color),
                  Positioned.fill(
                    child: ClipRect(
                      clipper: _From(_held.value),
                      child: ColoredBox(color: widget.color, child: label(context.colors.surface)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The left part of something, [share] of its width.
class _From extends CustomClipper<Rect> {
  const _From(this.share);

  final double share;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * share, size.height);

  @override
  bool shouldReclip(_From old) => old.share != share;
}
