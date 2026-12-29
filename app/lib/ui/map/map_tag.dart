import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:ski_core/ski_core.dart';

import '../theme/colors.dart';
import '../theme/map_colors.dart';

/// A small label on the map: a name in bold and a [note], on [color] with a
/// yellow rim.
@immutable
class MapTag {
  const MapTag({required this.at, required this.title, required this.note, required this.color});

  /// Where its middle lies.
  final GeoPoint at;
  final String title;
  final String note;
  final Color color;

  static const _height = 34.0;

  /// Name of the image drawn for this tag.
  String get icon => 'tag-$title-$note-${hex(color)}';

  Size get size {
    final text = _text();
    final size = Size((text.width + 24).ceilToDouble(), _height);
    text.dispose();
    return size;
  }

  void paint(Canvas canvas) {
    final text = _text();
    final pill = RRect.fromLTRBR(1.5, 1.5, text.width + 22.5, 32.5, const Radius.circular(15.5));
    canvas
      ..drawRRect(pill, Paint()..color = color)
      ..drawRRect(
        pill,
        Paint()
          ..color = SkiColors.go
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    text
      ..paint(canvas, Offset(12, (_height - text.height) / 2))
      ..dispose();
  }

  TextPainter _text() => TextPainter(
    text: TextSpan(
      text: title,
      style: TextStyle(
        fontFamily: 'Barlow',
        fontWeight: FontWeight.w700,
        fontSize: 16,
        height: 1,
        color: inkOn(color),
      ),
      children: [
        TextSpan(
          text: '  $note',
          style: const TextStyle(fontWeight: FontWeight.w500),
        ),
      ],
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();

  @override
  bool operator ==(Object other) =>
      other is MapTag &&
      other.at == at &&
      other.title == title &&
      other.note == note &&
      other.color == color;

  @override
  int get hashCode => Object.hash(at, title, note, color);
}
