import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../services.dart';

/// Keeps the phone finding out where it is while the map in it is on screen and
/// nothing is recorded. The map itself asks Android only for a rough place from
/// wifi and phone masts, and on a mountain there is often none.
class PhonePlace extends StatefulWidget {
  const PhonePlace({super.key, required this.wanted, required this.onFix, required this.child});

  final bool wanted;
  final ValueChanged<TrackPoint> onFix;
  final Widget child;

  @override
  State<PhonePlace> createState() => _PhonePlaceState();
}

class _PhonePlaceState extends State<PhonePlace> {
  RecorderController? _recorder;
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<TrackPoint>? _fixes;

  /// After Google's services were restarted, for example by an update, a request
  /// from before can stay without an answer. A new one gets it.
  static const _patience = Duration(minutes: 1);
  Timer? _silence;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onShow: _look, onHide: _look);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final recorder = context.services.recorder;
    if (recorder != _recorder) {
      _leave();
      _recorder = recorder..live.addListener(_look);
    }
    _look();
  }

  @override
  void didUpdateWidget(PhonePlace old) {
    super.didUpdateWidget(old);
    _look();
  }

  @override
  void dispose() {
    _leave();
    _lifecycle.dispose();
    super.dispose();
  }

  void _leave() {
    _recorder?.live.removeListener(_look);
    _stop();
  }

  void _listen() {
    _stop();
    _silence = Timer(_patience, _listen);
    _fixes = _recorder!.locate().listen((fix) {
      _silence?.cancel();
      _silence = Timer(_patience, _listen);
      widget.onFix(fix);
    });
  }

  void _stop() {
    _silence?.cancel();
    unawaited(_fixes?.cancel());
    _fixes = null;
  }

  void _look() {
    final recorder = _recorder!;
    final app = WidgetsBinding.instance.lifecycleState;
    final visible =
        app == null || app == AppLifecycleState.resumed || app == AppLifecycleState.inactive;
    final listens =
        widget.wanted &&
        visible &&
        TickerMode.valuesOf(context).enabled &&
        recorder.live.value.status != RecorderStatus.recording;
    if (listens == (_fixes != null)) return;
    if (listens) {
      _listen();
    } else {
      _stop();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
