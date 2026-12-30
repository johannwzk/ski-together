import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';

/// Round floating button on the map.
class MapButton extends StatelessWidget {
  const MapButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.size = largest,
  });

  static const largest = 58.0;

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Material(
      color: context.colors.surface,
      elevation: 3,
      shadowColor: Colors.black54,
      shape: CircleBorder(side: BorderSide(color: context.colors.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox.square(
          dimension: size,
          child: Icon(icon, size: 28, color: context.colors.ink, semanticLabel: label),
        ),
      ),
    ),
  );
}

/// Round buttons above each other in the lower right corner, the last one lowest,
/// with [notes] to their left. Buttons that do not fit into [height] stand in
/// more columns, and the notes below them.
class MapButtons extends StatelessWidget {
  const MapButtons({super.key, required this.height, required this.notes, required this.buttons});

  final double height;
  final Widget notes;
  final List<({IconData icon, String label, VoidCallback onPressed})> buttons;

  /// What [count] buttons cover above the panel, so that nothing important is put there.
  static EdgeInsets covers(double height, int count) {
    final one = _rowsIn(height, count) >= count;
    final rows = _rowsIn(one ? height : height - 24, count);
    const each = MapButton.largest + _gap;
    // A single row is as good as all of the width.
    return rows == 1
        ? const EdgeInsets.only(bottom: each + 30)
        : EdgeInsets.only(right: (count / rows).ceil() * each + 14);
  }

  static const _gap = 10.0;

  /// Large enough for gloves.
  static const _smallest = 52.0;

  /// A swipe that starts here belongs to the map below, and turns no page.
  @override
  Widget build(BuildContext context) => GestureDetector(
    excludeFromSemantics: true,
    onHorizontalDragStart: (_) {},
    child: _content(context),
  );

  Widget _content(BuildContext context) {
    final noteHeight = MediaQuery.textScalerOf(context).scale(24);
    final oneColumn = _rowsIn(height, buttons.length) >= buttons.length;
    final room = oneColumn ? height : height - noteHeight;
    final rows = _rowsIn(room, buttons.length);
    final size = ((room - _gap) / rows - _gap).clamp(_smallest, MapButton.largest);
    final columns = Padding(
      padding: const EdgeInsets.only(right: 14, bottom: _gap),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: _gap,
        textDirection: TextDirection.rtl,
        children: [
          for (var i = 0; i < buttons.length; i += rows)
            Column(
              mainAxisSize: MainAxisSize.min,
              spacing: _gap,
              verticalDirection: VerticalDirection.up,
              children: [
                for (final b in buttons.reversed.skip(i).take(rows))
                  MapButton(icon: b.icon, label: b.label, onPressed: b.onPressed, size: size),
              ],
            ),
        ],
      ),
    );
    if (oneColumn) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: notes),
          columns,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(alignment: Alignment.centerRight, child: columns),
        notes,
      ],
    );
  }

  static int _rowsIn(double room, int count) =>
      ((room - _gap) / (_smallest + _gap)).floor().clamp(1, count);
}
