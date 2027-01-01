import 'package:material_ui/material_ui.dart';

/// Shows a menu where the finger was held down.
Future<T?> showMenuAt<T>(BuildContext context, Offset at, List<PopupMenuEntry<T>> items) {
  Feedback.forLongPress(context);
  final screen = Overlay.of(context).context.findRenderObject()! as RenderBox;
  return showMenu<T>(
    context: context,
    position: RelativeRect.fromSize(screen.globalToLocal(at) & Size.zero, screen.size),
    items: items,
  );
}
