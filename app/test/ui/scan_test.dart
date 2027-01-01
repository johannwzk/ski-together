import 'dart:async';
import 'dart:math';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/ui/strings.dart';
import 'package:skitogether/ui/together/qr_reader.dart';
import 'package:skitogether/ui/together/scan_page.dart';
import 'package:zxing2/qrcode.dart';

const _link = 'https://ski.example.org/j/K7PM3QXR';

/// A photo of a code on a screen, as the camera gives it: 1280 x 720, with filled up rows.
GreyPicture photo(
  String text, {
  double size = 380,
  double turned = 0,
  double tilted = 0,
  double blur = 0,
  double noise = 0,
  int dark = 20,
  int light = 235,
  double shadow = 0,
}) {
  const width = 1280, height = 720, rowLength = 1344;
  final code = Encoder.encode(text, ErrorCorrectionLevel.l).matrix!;
  final n = code.width, random = Random(7);
  final bytes = Uint8List(rowLength * (height - 1) + width);
  final c = cos(turned), s = sin(turned);

  double at(double x, double y) {
    final dx = x - width / 2, dy = y - height / 2;
    // Seen from the side, one edge is farther away: with 0.15 about as much as when a code of
    // 5 cm is held at an angle of 45 degrees and 25 cm away.
    final far = 1 + tilted * dx / size;
    final u = (c * dx + s * dy) * far / size + 0.5, v = (c * dy - s * dx) * far / size + 0.5;
    final col = (u * n).floor(), row = (v * n).floor();
    if (u < -0.15 || v < -0.15 || u > 1.15 || v > 1.15) return dark + 30;
    if (col < 0 || row < 0 || col >= n || row >= n) return light.toDouble();
    return (code.get(col, row) == 1 ? dark : light).toDouble();
  }

  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      var sum = 0.0;
      for (final (i, j) in const [(-1, -1), (1, -1), (-1, 1), (1, 1), (0, 0)]) {
        sum += at(x + i * max(blur, 0.3), y + j * max(blur, 0.3));
      }
      final value = sum / 5 * (1 - shadow * x / width) + (random.nextDouble() - 0.5) * noise;
      bytes[y * rowLength + x] = value.round().clamp(0, 255);
    }
  }
  return GreyPicture(bytes: bytes, width: width, height: height, rowLength: rowLength);
}

void main() {
  group('a code is read', () {
    for (final (what, picture) in [
      ('straight', () => photo(_link)),
      ('small', () => photo(_link, size: 130)),
      ('large', () => photo(_link, size: 600)),
      ('on its side', () => photo(_link, turned: pi / 2)),
      ('slanted', () => photo(_link, turned: 0.5)),
      ('from the side', () => photo(_link, tilted: 0.18)),
      ('blurred', () => photo(_link, blur: 5)),
      ('with noise', () => photo(_link, noise: 110)),
      ('on a dim screen', () => photo(_link, dark: 30, light: 75, noise: 10)),
      ('half in the shadow', () => photo(_link, shadow: 0.8)),
      ('all of it', () => photo(_link, turned: 2.6, tilted: 0.1, blur: 2, noise: 50, shadow: 0.4)),
    ]) {
      test(what, () {
        final photo = picture(), watch = Stopwatch()..start();
        expect(qrIn(photo), _link);
        printOnFailure('${watch.elapsedMilliseconds} ms');
      });
    }

    test('but not in a picture without one', () {
      expect(qrIn(photo(_link, size: 1)), null);
      expect(qrIn(photo(_link, size: 1, noise: 200)), null);
    });
  });

  group('the page', () {
    late _Camera camera;
    setUp(() => CameraPlatform.instance = camera = _Camera());

    Future<List<Invite?>> open(WidgetTester tester) async {
      final found = <Invite?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => found.add(
                await Navigator.push(
                  context,
                  MaterialPageRoute<Invite>(builder: (_) => const ScanPage()),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return found;
    }

    /// Reading runs beside the test.
    Future<void> show(WidgetTester tester, GreyPicture picture) async {
      await tester.runAsync(() async {
        camera.show(picture);
        await Future<void>.delayed(const Duration(seconds: 2));
      });
      await tester.pumpAndSettle();
    }

    testWidgets('comes back with the invite', (tester) async {
      final found = await open(tester);
      expect(find.text('preview'), findsOneWidget);
      expect(find.text(S.scanText), findsOneWidget);
      expect(camera.audio, isFalse);
      await show(tester, photo(_link));
      expect(found.single?.code, 'K7PM3QXR');
      expect(find.byType(ScanPage), findsNothing);
      expect(camera.open, 0);
    });

    testWidgets('says that it is another code, and goes on', (tester) async {
      final found = await open(tester);
      await show(tester, photo('https://example.org/menu'));
      expect(find.text(S.joinInvalid), findsOneWidget);
      await show(tester, photo(_link));
      expect(found.single?.code, 'K7PM3QXR');
    });

    testWidgets('says that the camera is not allowed, until it is', (tester) async {
      camera.allowed = false;
      await open(tester);
      expect(find.text(S.scanDenied), findsOneWidget);
      expect(camera.open, 0);

      // Android's question goes away again. Whoever has just said no is not asked once more.
      for (final state in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(camera.asked, 1);

      camera.allowed = true;
      for (final state in [AppLifecycleState.paused, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(find.text(S.scanDenied), findsNothing);
      expect(find.text('preview'), findsOneWidget);
    });

    testWidgets('leaves the camera to other apps', (tester) async {
      await open(tester);
      expect(camera.open, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pumpAndSettle();
      expect(camera.open, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(camera.open, 1);
    });

    testWidgets('a phone without a camera', (tester) async {
      camera.cameras = [];
      await open(tester);
      expect(find.text(S.scanDenied), findsOneWidget);
    });
  });
}

class _Camera extends CameraPlatform {
  bool allowed = true;
  bool? audio;
  int open = 0, asked = 0;
  var cameras = const [
    CameraDescription(name: 'back', lensDirection: CameraLensDirection.back, sensorOrientation: 90),
  ];
  final _frames = StreamController<CameraImageData>.broadcast();
  final _errors = StreamController<CameraErrorEvent>.broadcast();

  void show(GreyPicture picture) => _frames.add(
    CameraImageData(
      format: const CameraImageFormat(ImageFormatGroup.yuv420, raw: 35),
      width: picture.width,
      height: picture.height,
      planes: [CameraImagePlane(bytes: picture.bytes, bytesPerRow: picture.rowLength)],
    ),
  );

  @override
  Future<List<CameraDescription>> availableCameras() async => cameras;

  @override
  Future<int> createCameraWithSettings(
    CameraDescription cameraDescription,
    MediaSettings mediaSettings,
  ) async {
    audio = mediaSettings.enableAudio;
    asked++;
    if (!allowed) throw PlatformException(code: 'CameraAccessDenied');
    open++;
    return 1;
  }

  @override
  Future<void> initializeCamera(
    int cameraId, {
    ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown,
  }) async {}

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) => Stream.value(
    CameraInitializedEvent(cameraId, 1280, 720, ExposureMode.auto, true, FocusMode.auto, true),
  );

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) => _errors.stream;

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() => const Stream.empty();

  @override
  bool supportsImageStreaming() => true;

  @override
  Stream<CameraImageData> onStreamedFrameAvailable(
    int cameraId, {
    CameraImageStreamOptions? options,
  }) => _frames.stream;

  @override
  Widget buildPreview(int cameraId) => const Text('preview');

  @override
  Future<void> dispose(int cameraId) async {
    if (cameraId == 1) open--;
  }
}
