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

  /// Large enough for gloves.
  static const smallest = 52.0;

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
/// with [note] and [credits] to their left. Buttons that do not fit into [height]
/// stand in more columns, and the credits below them.
class MapButtons extends StatelessWidget {
  const MapButtons({
    super.key,
    required this.height,
    required this.note,
    required this.credits,
    required this.buttons,
  });

  final double height;

  /// What the map cannot show at the moment.
  final String? note;
  final MapCredits? credits;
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

  /// A swipe that starts here belongs to the map below, and turns no page.
  @override
  Widget build(BuildContext context) => GestureDetector(
    excludeFromSemantics: true,
    onHorizontalDragStart: (_) {},
    child: _content(context),
  );

  Widget _content(BuildContext context) {
    final creditsHeight = MediaQuery.textScalerOf(context).scale(24);
    final oneColumn = _rowsIn(height, buttons.length) >= buttons.length;
    final room = oneColumn ? height : height - creditsHeight;
    final rows = _rowsIn(room, buttons.length);
    final size = ((room - _gap) / rows - _gap).clamp(MapButton.smallest, MapButton.largest);
    // The first one stands on the right.
    final columns = [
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
    ];
    if (oneColumn) {
      final bubble = note == null ? null : _Note(note!);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [?bubble, ?credits],
            ),
          ),
          _row(columns),
        ],
      );
    }

    // The note is never below the buttons: there it would push the highest one under
    // the header. Three columns leave it no width, so it stands on the last one,
    // or on all of them if that one is as high as the others.
    final onLast = columns.length > 2 && buttons.length % rows != 0;
    final onAll = columns.length > 2 && !onLast;
    // That high it stands beside the button for help in the upper left corner.
    final left = onLast || onAll ? MapButton.smallest + 2 * _gap : 14.0;
    final bubble = note == null ? null : _Note(note!, left: left);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (onAll) ?bubble,
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!onAll) ?bubble,
                  if (onLast)
                    Align(
                      alignment: Alignment.centerRight,
                      child: _row([columns.last], right: _gap),
                    ),
                ],
              ),
            ),
            _row(onLast ? columns.sublist(0, columns.length - 1) : columns),
          ],
        ),
        // Always one line, since there is room for no more.
        if (credits != null) FittedBox(fit: BoxFit.scaleDown, child: credits),
      ],
    );
  }

  Widget _row(List<Widget> columns, {double right = 14}) => Padding(
    padding: EdgeInsets.only(right: right, bottom: _gap),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: _gap,
      textDirection: TextDirection.rtl,
      children: columns,
    ),
  );

  static int _rowsIn(double room, int count) =>
      ((room - _gap) / (MapButton.smallest + _gap)).floor().clamp(1, count);
}

class _Note extends StatelessWidget {
  const _Note(this.text, {this.left = 14});

  final String text;
  final double left;

  @override
  Widget build(BuildContext context) => Container(
    margin: EdgeInsets.fromLTRB(left, 0, 14, 8),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: context.colors.surface,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      text,
      maxLines: 4,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.labelSmall!.copyWith(color: context.colors.ink),
    ),
  );
}

/// Whose map it is, required by the licences.
class MapCredits extends StatelessWidget {
  const MapCredits(this.text, {super.key, required this.onTap});

  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Container(
      color: context.colors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Text(text, style: Theme.of(context).textTheme.labelSmall!.copyWith(fontSize: 11)),
    ),
  );
}
