import 'package:flutter/services.dart';

/// Cuts a page of a PDF into tiles at `level/x_y.jpg`, see `PdfService.kt`.
abstract class PdfTiles {
  /// The [crop] of the page (left, top, right, bottom in parts of it), [width] pixels wide,
  /// as [levels] sizes into the folder [into]. A page behind the last one means the last.
  Future<({int width, int height})> render({
    required String pdf,
    required int page,
    required List<double> crop,
    required int width,
    required int levels,
    required String into,
    required void Function(double share) onProgress,
  });

  void cancel();
}

/// There is no room left on the phone.
class NoRoomForTiles implements Exception {}

class AndroidPdfTiles implements PdfTiles {
  static const _channel = MethodChannel('skitogether/pdf');

  @override
  Future<({int width, int height})> render({
    required String pdf,
    required int page,
    required List<double> crop,
    required int width,
    required int levels,
    required String into,
    required void Function(double share) onProgress,
  }) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'progress') onProgress(call.arguments as double);
    });
    try {
      final size = await _channel.invokeMapMethod<String, int>('render', {
        'pdf': pdf,
        'page': page,
        'crop': crop,
        'width': width,
        'levels': levels,
        'into': into,
      });
      return (width: size!['width']!, height: size['height']!);
    } on PlatformException catch (e) {
      if (e.code == 'full') throw NoRoomForTiles();
      rethrow;
    } finally {
      _channel.setMethodCallHandler(null);
    }
  }

  @override
  void cancel() => _channel.invokeMethod<void>('cancel').ignore();
}
