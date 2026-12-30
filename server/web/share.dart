import 'dart:async';
import 'dart:js_interop';

import 'package:ski_core/ski_core.dart';
import 'package:web/web.dart' as web;

import 'api.dart';
import 'dom.dart';

/// Shows the others where this phone is, for as long as somebody looks at the page:
/// browsers get no position while the phone is locked.
class Sharing {
  Sharing({required this.token, required this.onChanged, required this.onFirstSent});

  final String token;
  final void Function() onChanged;

  /// The server has a place now, so the others can see it.
  final void Function() onFirstSent;

  bool get on => _on;

  /// The last place found, null when not sharing.
  LivePosition? get position => _position;

  /// Why there is nothing to share, null when all is well.
  String? get trouble => _trouble;

  bool _on = false, _sending = false;
  LivePosition? _position, _sent;
  String? _trouble;
  int? _watch;
  Timer? _timer;
  static const _again = Duration(seconds: 5);
  DateTime _asked = DateTime(0);

  void toggle() => unawaited(_on ? stop() : _start());

  Future<void> _start() async {
    _on = true;
    _trouble = null;
    wake();
    onChanged();
    // Undoes [stop], after which the server takes no positions.
    while (_on && !await _tell({'paused': false})) {
      await Future<void>.delayed(_again);
    }
    await _send();
  }

  /// Also takes the last position away from the others.
  Future<void> stop({String? trouble}) async {
    _on = false;
    _position = _sent = null;
    _trouble = trouble;
    wake();
    onChanged();
    while (!_on && !await _tell({'paused': true})) {
      _trouble = t.stillShared;
      onChanged();
      await Future<void>.delayed(_again);
    }
    if (_on) return;
    _trouble = trouble;
    onChanged();
  }

  /// Looks for the position, or stops looking, depending on whether the page is visible.
  void wake() {
    _timer?.cancel();
    if (_watch case final id?) web.window.navigator.geolocation.clearWatch(id);
    _watch = null;
    if (!_on || web.document.hidden) return;
    _look();
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      // Somebody who stands still may not be reported again.
      final seen = _position?.time ?? _asked;
      final now = serverNow();
      if (now.difference(seen).inSeconds > 40 && now.difference(_asked).inSeconds > 40) _look();
      unawaited(_send());
    });
  }

  void _look() {
    final geolocation = web.window.navigator.geolocation;
    if (_watch case final id?) geolocation.clearWatch(id);
    _asked = serverNow();
    _watch = geolocation.watchPosition(
      _found.toJS,
      _failed.toJS,
      web.PositionOptions(enableHighAccuracy: true, maximumAge: 0, timeout: 30000),
    );
  }

  void _found(web.GeolocationPosition found) {
    if (!_on) return;
    final at = found.coords;
    final first = _position == null;
    _position = LivePosition(
      lat: at.latitude,
      lon: at.longitude,
      time: serverNow(),
      ele: at.altitude,
      speed: at.speed,
      accuracy: at.accuracy,
    );
    _trouble = null;
    if (first) unawaited(_send());
    onChanged();
  }

  void _failed(web.GeolocationPositionError error) {
    if (!_on) return;
    if (error.code == web.GeolocationPositionError.PERMISSION_DENIED) {
      unawaited(stop(trouble: t.notAllowed));
    } else if (_position == null) {
      _trouble = t.stillLooking;
      onChanged();
    }
  }

  Future<void> _send() async {
    final position = _position;
    if (!_on || _sending || position == null || identical(position, _sent)) return;
    _sending = true;
    try {
      await callServer('POST', '/api/position', body: position.toJson(), token: token);
      final first = _sent == null;
      _sent = position;
      if (first) onFirstSent();
    } catch (_) {
      // The next round tries again; the page itself says when there is no connection.
    } finally {
      _sending = false;
    }
  }

  /// False when it has to be tried again.
  Future<bool> _tell(Map<String, Object?> change) async {
    try {
      await callServer('PATCH', '/api/me', body: change, token: token);
      return true;
    } on ApiFailure catch (e) {
      return e.status == 401 || e.status == 404;
    } catch (_) {
      return false;
    }
  }

  void close() {
    _on = false;
    _position = null;
    wake();
  }
}
