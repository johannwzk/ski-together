import 'dart:async';

import 'package:flutter/widgets.dart';

/// Calls [onClock] again and again, but only while this is on screen: not with
/// the phone in a pocket, and not behind another tab or page. Back on screen it
/// calls at once, since what is shown may be old by then.
mixin ScreenClock<T extends StatefulWidget> on State<T> {
  /// The time until the next call. After a change call [restartClock].
  Duration get every;

  void onClock();

  bool get isOnScreen => _shown;

  /// [isOnScreen] has changed. This may be the middle of a build.
  void onScreen() {}

  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onShow: _look, onHide: _look);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _look();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _look() {
    final app = WidgetsBinding.instance.lifecycleState;
    final visible =
        app == null || app == AppLifecycleState.resumed || app == AppLifecycleState.inactive;
    final shown = visible && TickerMode.valuesOf(context).enabled;
    if (shown == _shown) return;
    _shown = shown;
    onScreen();
    restartClock();
    // This may be the middle of a build.
    if (shown) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? onClock() : null);
  }

  void restartClock() {
    _timer?.cancel();
    if (_shown) _timer = Timer.periodic(every, (_) => onClock());
  }
}
