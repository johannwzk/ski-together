import 'package:flutter/widgets.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/bootstrap.dart';

/// The app without its screens, for recording_survives.sh: starts recording at
/// the first launch. Later launches only connect, so continuing is up to the app.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final services = await createServices();
  final recorder = services.recorder;
  if (recorder.live.value.status == RecorderStatus.idle) await recorder.start();
  runApp(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: ValueListenableBuilder(
          valueListenable: recorder.live,
          builder: (_, live, _) => Text('${live.status.name} ${live.pointCount} points'),
        ),
      ),
    ),
  );
}
