import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Follows a finger from left to right and reports where it is, 0 to 1.
///
/// Inside a list it waits until the finger clearly moves sideways, so that the
/// list still scrolls. With [atOnce] it reacts to the first touch.
class ScrubArea extends StatefulWidget {
  const ScrubArea({
    super.key,
    required this.onScrub,
    required this.child,
    this.left = 0,
    this.right = 0,
    this.atOnce = false,
    this.position,
  });

  final ValueChanged<double> onScrub;
  final Widget child;

  /// Space beside the scale.
  final double left, right;
  final bool atOnce;

  /// Where the thumb is now. Picked up anywhere on it, it does not jump.
  final double Function()? position;

  @override
  State<ScrubArea> createState() => _ScrubAreaState();
}

class _ScrubAreaState extends State<ScrubArea> {
  static const _thumbPx = 26.0;

  /// A finger that rested and then moves this little is only being lifted.
  static const _rollPx = 12.0;
  static const _rested = Duration(milliseconds: 60);

  var _offset = 0.0;
  var _x = 0.0;
  Duration? _at;

  // Where the finger rested last, until it clearly moves on.
  double? _restX;

  double get _width => (context.size!.width - widget.left - widget.right).clamp(1, double.infinity);

  void _show(double x) {
    _x = x;
    widget.onScrub(((x + _offset - widget.left) / _width).clamp(0.0, 1.0));
  }

  void _start(DragStartDetails d) {
    _at = d.sourceTimeStamp;
    _restX = null;
    _offset = 0;
    if (widget.position?.call() case final position?) {
      final away = widget.left + position * _width - d.localPosition.dx;
      if (away.abs() <= _thumbPx) _offset = away;
    }
    _show(d.localPosition.dx);
  }

  void _update(DragUpdateDetails d) {
    final now = d.sourceTimeStamp, before = _at;
    if (now != null && before != null && now - before >= _rested) _restX = _x;
    _at = now;
    if (_restX case final rest? when (d.localPosition.dx - rest).abs() > _rollPx) _restX = null;
    _show(d.localPosition.dx);
  }

  void _end(DragEndDetails _) {
    if (_restX case final rest?) _show(rest);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    // Otherwise the position would lag behind by the way to a clear drag.
    dragStartBehavior: DragStartBehavior.down,
    onHorizontalDragStart: _start,
    onHorizontalDragUpdate: _update,
    onHorizontalDragEnd: _end,
    // Alone, the drag wins at the first touch.
    onTapUp: widget.atOnce
        ? null
        : (d) {
            _offset = 0;
            _show(d.localPosition.dx);
          },
    child: widget.child,
  );
}
