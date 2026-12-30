import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../theme/colors.dart';

/// From this zoom level on, huts are on the map and can be tapped.
const placesMinZoom = 13.0;

/// Where pistes meet: from here on there is room for the dots between the names.
const junctionsMinZoom = 14.0;

/// Toilets only matter from close up.
const toiletsMinZoom = 14.5;

/// Name of the map image for this kind of place.
String placeImage(PlaceKind kind) => 'place-${kind.name}';

IconData placeIcon(PlaceKind kind) => switch (kind) {
  PlaceKind.hut || PlaceKind.restaurant => Icons.restaurant_rounded,
  PlaceKind.cafe => Icons.local_cafe_rounded,
  PlaceKind.bar => Icons.local_bar_rounded,
  PlaceKind.toilets => Icons.wc_rounded,
};

/// Name of the map image for a place of one's own.
const ownPlaceImage = 'place-own';
const ownPlaceIcon = Icons.star_rounded;

/// Square, so that nobody takes it for a friend. Brown is no piste colour.
const placeColor = Color(0xFF7A4A12);
const placeSignSize = Size(26, 26);

void paintPlaceSign(Canvas canvas, PlaceKind kind, {required bool dark}) => _paintSign(
  canvas,
  placeIcon(kind),
  dark: dark,
  color: dark ? const Color(0xFFE2B98A) : placeColor,
  ink: dark ? const Color(0xFF0B1217) : Colors.white,
);

/// The other way round for the dark map, or it would be lost there.
void paintOwnPlaceSign(Canvas canvas, {required bool dark}) => _paintSign(
  canvas,
  ownPlaceIcon,
  dark: dark,
  color: dark ? SkiColors.go : SkiColors.onGo,
  ink: dark ? SkiColors.onGo : SkiColors.go,
);

void _paintSign(
  Canvas canvas,
  IconData icon, {
  required bool dark,
  required Color color,
  required Color ink,
}) {
  final all = Offset.zero & placeSignSize;
  canvas
    ..drawRRect(
      RRect.fromRectAndRadius(all, const Radius.circular(8)),
      Paint()..color = dark ? const Color(0xFF0B1217) : Colors.white,
    )
    ..drawRRect(
      RRect.fromRectAndRadius(all.deflate(2), const Radius.circular(6)),
      Paint()..color = color,
    );
  final glyph = TextPainter(
    text: TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(
        fontFamily: icon.fontFamily,
        fontSize: 17,
        height: 1,
        color: ink,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  glyph.paint(canvas, all.center - glyph.size.center(Offset.zero));
}
