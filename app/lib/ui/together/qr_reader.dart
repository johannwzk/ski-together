import 'dart:isolate';
import 'dart:typed_data';

import 'package:zxing2/qrcode.dart';

/// The brightness of a picture, a byte for each pixel.
class GreyPicture {
  const GreyPicture({
    required this.bytes,
    required this.width,
    required this.height,
    required this.rowLength,
  });

  final Uint8List bytes;
  final int width, height;

  /// Cameras may fill up each row with bytes that are not in the picture.
  final int rowLength;
}

/// The text of the QR code in a picture, or null. All of it stays on the phone.
Future<String?> readQr(GreyPicture picture) => Isolate.run(() => qrIn(picture));

String? qrIn(GreyPicture picture) {
  final GreyPicture(:bytes, :width, :height, :rowLength) = picture;
  // The last row often comes without the filling.
  var grey = bytes;
  if (grey.length < rowLength * height) {
    grey = Uint8List(rowLength * height)..setRange(0, bytes.length, bytes);
  }
  final source = RGBLuminanceSource.crop(
    Int8List.sublistView(grey),
    rowLength,
    height,
    0,
    0,
    width,
    height,
  );
  final hints = DecodeHints()..put(DecodeHintType.tryHarder);
  // The first copes with shadows and glare, the second with a blurred picture.
  for (final binarizer in [HybridBinarizer(source), GlobalHistogramBinarizer(source)]) {
    try {
      return QRCodeReader().decode(BinaryBitmap(binarizer), hints: hints).text;
    } on Exception {
      // None, or not readable.
    } on Error {
      // The package also stumbles over things that only look like a code.
    }
  }
  return null;
}
