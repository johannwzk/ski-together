import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Tells as soon as a hand moves or zooms the map below. The map itself only
/// says that it moved, not who moved it.
class HandMoves extends StatefulWidget {
  const HandMoves({super.key, required this.onMove, required this.child});

  final VoidCallback? onMove;
  final Widget child;

  @override
  State<HandMoves> createState() => _HandMovesState();
}

class _HandMovesState extends State<HandMoves> {
  /// Where the fingers touched the map.
  final Map<int, Offset> _fingers = {};
  Duration? _lastTouch;

  void _down(PointerDownEvent touch) {
    // Two taps, or two fingers, zoom without moving at all.
    final last = _lastTouch;
    if (_fingers.isNotEmpty || last != null && touch.timeStamp - last < kDoubleTapTimeout) {
      widget.onMove?.call();
    }
    _fingers[touch.pointer] = touch.position;
    _lastTouch = touch.timeStamp;
  }

  void _move(PointerMoveEvent touch) {
    final from = _fingers[touch.pointer];
    // A tap trembles a little, above all in gloves.
    if (from != null && (touch.position - from).distance > kTouchSlop / 2) widget.onMove?.call();
  }

  void _up(PointerEvent touch) {
    _fingers.remove(touch.pointer);
    _lastTouch = touch.timeStamp;
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _down,
    onPointerMove: _move,
    onPointerUp: _up,
    onPointerCancel: _up,
    child: widget.child,
  );
}
