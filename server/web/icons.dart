import 'dart:js_interop';
import 'dart:math' as math;

import 'package:ski_core/ski_core.dart';
import 'package:web/web.dart' as web;

import 'status.dart';

/// The pictures of `app/lib/ui/map/map_icons.dart`, drawn on a canvas.
const iconScale = 3;

const _ink = '#0e1a24';

Future<void> loadIconFont() async {
  try {
    await web.document.fonts.load('700 16px Barlow').toDart;
  } catch (_) {
    // Then the initials come in the browser's own font.
  }
}

web.ImageData _draw(int width, int height, void Function(web.CanvasRenderingContext2D c) paint) {
  final canvas = web.HTMLCanvasElement()
    ..width = width * iconScale
    ..height = height * iconScale;
  final c = canvas.getContext('2d')! as web.CanvasRenderingContext2D..scale(iconScale, iconScale);
  paint(c);
  return c.getImageData(0, 0, canvas.width, canvas.height);
}

/// White chevron pointing along the line.
web.ImageData arrowIcon() => _draw(12, 12, (c) {
  c
    ..strokeStyle = '#ffffff'.toJS
    ..lineWidth = 1.5
    ..lineCap = 'round'
    ..lineJoin = 'round'
    ..stroke(web.Path2D('M4.4 3L7.8 6L4.4 9'.toJS));
});

/// A slim arrowhead for lines too thin to hold a chevron.
web.ImageData headIcon(PisteColors colors) => _draw(12, 12, (c) {
  final head = web.Path2D('M10 6L2.5 9.4L4 6L2.5 2.6Z'.toJS);
  c
    ..strokeStyle = '${colors.casing}b3'.toJS
    ..lineWidth = 0.8
    ..lineJoin = 'round'
    ..stroke(head)
    ..fillStyle = colors.color.toJS
    ..fill(head);
});

/// The ground for a piste number of so many letters.
web.ImageData signIcon(PisteColors colors, int letters) {
  final width = 11 + 5.5 * letters;
  return _draw(width.round(), 17, (c) {
    void sign(double rim, String color) => c
      ..beginPath()
      // Half a circle at each end; `roundRect` is missing before iOS 16.
      ..arc(8.5, 8.5, 8.5 - rim, math.pi / 2, math.pi * 1.5)
      ..arc(width.round() - 8.5, 8.5, 8.5 - rim, -math.pi / 2, math.pi / 2)
      ..fillStyle = color.toJS
      ..fill();
    sign(1, colors.casing);
    sign(2, colors.color);
  });
}

/// A pin with a flag, its tip at the bottom centre.
web.ImageData meetIcon() => _draw(44, 54, (c) {
  final pin = web.Path2D('M22 52C18 44 4 34 4 21A18 18 0 0 1 40 21C40 34 26 44 22 52Z'.toJS);
  final flag = web.Path2D('M15 12h3v20h-3zM19 12L32 17L19 22Z'.toJS);
  c
    ..strokeStyle = '#ffffff'.toJS
    ..lineWidth = 4
    ..lineJoin = 'round'
    ..stroke(pin)
    ..fillStyle = _ink.toJS
    ..fill(pin)
    ..fillStyle = '#ffc800'.toJS
    ..fill(flag);
});

/// A friend's circle with initials; grey with a coloured rim when old.
web.ImageData personIcon(FriendView f, {required bool dark}) => _draw(42, 42, (c) {
  final own = cssColor(f.member.color);
  final fill = !f.old
      ? own
      : dark
      ? '#3b4a55'
      : '#dbe2e7';
  void disc(double radius, String color) => c
    ..beginPath()
    ..arc(21, 21, radius, 0, 2 * math.pi)
    ..fillStyle = color.toJS
    ..fill();
  disc(20.5, dark ? '#0b1217' : '#ffffff');
  disc(17.5, own);
  if (f.old) disc(14.5, fill);
  final text = initialsOf(f.member.name);
  c
    ..font = '700 16px Barlow, sans-serif'
    ..textAlign = 'center'
    ..textBaseline = 'alphabetic'
    ..fillStyle = (f.old ? (dark ? '#ffffff' : _ink) : inkOn(f.member.color)).toJS
    ..translate(21, 21);
  final size = c.measureText(text);
  final shrink = math.min(1.0, 28 / size.width);
  c
    ..scale(shrink, shrink)
    ..fillText(text, 0, (size.actualBoundingBoxAscent - size.actualBoundingBoxDescent) / 2);
});

String cssColor(int color) => '#${color.toRadixString(16).padLeft(6, '0')}';

/// Dark or white, whichever can be read on [color].
String inkOn(int color) {
  double part(int shift) {
    final v = ((color >> shift) & 0xff) / 255;
    return v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  }

  final luminance = 0.2126 * part(16) + 0.7152 * part(8) + 0.0722 * part(0);
  return luminance > 0.32 ? _ink : '#ffffff';
}
