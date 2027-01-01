import 'dart:async';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../strings.dart';
import 'qr_reader.dart';

/// Camera view that returns the first [Invite] it sees.
class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> with WidgetsBindingObserver {
  CameraController? _camera;
  bool _denied = false;
  bool _away = false;
  bool _reading = false;
  bool _found = false;
  bool _wrong = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _camera?.dispose();
    super.dispose();
  }

  /// Other apps get the camera while this one is away. Whoever allows it in the settings
  /// meanwhile comes back to a working page. Android's own question whether the camera is allowed
  /// is no such way back, or it would ask again right after a no.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _away = true;
      final camera = _camera;
      if (camera == null) return;
      setState(() => _camera = null);
      camera.dispose();
    } else if (state == AppLifecycleState.resumed && _away) {
      _away = false;
      if (_camera == null) _start();
    }
  }

  Future<void> _start() async {
    CameraController? camera;
    try {
      final cameras = await availableCameras();
      if (!mounted || _camera != null) return;
      camera = _camera = CameraController(
        cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => cameras.first,
        ),
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.yuv420,
      );
      await camera.initialize();
      // Gone to the background meanwhile, or the page is closed.
      if (!mounted || _camera != camera) return;
      await camera.startImageStream(_look);
      if (mounted) setState(() => _denied = false);
    } on Object {
      // Not allowed, or there is no camera.
      if (!mounted || _camera != camera) return;
      setState(() {
        _camera = null;
        _denied = true;
      });
      unawaited(camera?.dispose());
    }
  }

  /// One picture at a time. Those that come meanwhile are left out.
  Future<void> _look(CameraImage image) async {
    if (_reading || _found) return;
    _reading = true;
    try {
      final grey = image.planes.first;
      final text = await readQr(
        GreyPicture(
          bytes: grey.bytes,
          width: image.width,
          height: image.height,
          rowLength: grey.bytesPerRow,
        ),
      );
      if (text == null || !mounted || _found) return;
      final invite = Invite.parse(text);
      if (invite == null) return setState(() => _wrong = true);
      _found = true;
      Navigator.pop(context, invite);
    } finally {
      _reading = false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.joinScan)),
    body: Column(
      children: [
        Expanded(
          child: _denied
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(S.scanDenied, textAlign: TextAlign.center),
                  ),
                )
              : _Preview(_camera),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              _wrong ? S.joinInvalid : S.scanText,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
        ),
      ],
    ),
  );
}

/// What the camera sees, over the whole width. Black until it is there.
class _Preview extends StatelessWidget {
  const _Preview(this.camera);

  final CameraController? camera;

  @override
  Widget build(BuildContext context) {
    final camera = this.camera;
    return ColoredBox(
      color: Colors.black,
      child: SizedBox.expand(
        child: camera == null || !camera.value.isInitialized
            ? null
            : ClipRect(
                child: FittedBox(
                  fit: BoxFit.cover,
                  // Any size does, CameraPreview keeps the shape of the picture itself.
                  child: SizedBox(width: 400, child: CameraPreview(camera)),
                ),
              ),
      ),
    );
  }
}
