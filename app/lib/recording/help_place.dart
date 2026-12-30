import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import '../data/database.dart';
import '../group/help_outbox.dart';
import '../group/membership.dart';
import 'position_sharer.dart';
import 'recorder.dart';

/// Tells the group now and then where I am while my call for help is out and it
/// does not see my recording: there is none, it is paused, or it is not shared.
class HelpPlace {
  HelpPlace({
    required this.db,
    required this.recorder,
    required this.sharer,
    required this.help,
    this.now = _utcNow,
  });

  final AppDb db;
  final Recorder recorder;
  final PositionSharer sharer;
  final HelpOutbox help;
  final DateTime Function() now;

  static DateTime _utcNow() => DateTime.now().toUtc();

  /// Whoever has called moves little, and the battery has to last.
  static const _everySeconds = 120;

  /// A phone that was off or in a valley needs a while to find itself.
  static const _lookSeconds = 60;
  static const _askSeconds = 5;
  static const _movedM = 30;

  int _tick = 0;
  int _next = 0;

  /// To be called once a second.
  void tick() {
    if (_tick++ < _next) return;
    _next = _tick + _askSeconds;
    if (!_calling) return;
    if (recorder.status != RecorderStatus.recording) {
      recorder.peek(_tell, seconds: _lookSeconds);
    } else {
      if (!(StoredMembership.read(db)?.sharingPaused ?? false)) return;
      final last = recorder.last;
      if (last == null || now().difference(last.time).abs() > const Duration(minutes: 1)) return;
      _tell(last);
    }
    _next = _tick + _everySeconds;
  }

  bool get _calling => switch (help.read()) {
    null => false,
    final call => !call.ended && !call.lost,
  };

  void _tell(TrackPoint fix) {
    // It may have ended while the GPS was looking.
    if (!_calling) return;
    final told = help.read()!.place;
    final unsure = fix.accuracy ?? 0;
    if (told == null || distanceM(told, fix.geo) > (unsure > _movedM ? unsure : _movedM)) {
      help.call(fix.geo, fix.accuracy);
    }
    // Friends go by the newest position, which else may be one from before.
    if (recorder.status != RecorderStatus.recording) sharer.share(fix);
  }
}
