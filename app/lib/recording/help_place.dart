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

  /// In a gully or indoors looking half of the time only empties the battery.
  static const _patience = 5;
  static const _seldomSeconds = 600;

  /// Better than nothing for whoever has to search.
  static const _roughM = 500;

  int _misses = 0;
  int _tick = 0;
  int _next = 0;

  /// To be called once a second.
  void tick() {
    if (_tick++ < _next) return;
    _next = _tick + _askSeconds;
    if (_call == null) {
      _misses = 0;
      return;
    }
    if (recorder.status != RecorderStatus.recording) {
      recorder.peek(_found, seconds: _lookSeconds, onNone: _missed);
    } else {
      if (!(StoredMembership.read(db)?.sharingPaused ?? false)) return;
      final last = recorder.last;
      if (last == null || now().difference(last.time).abs() > const Duration(minutes: 1)) return;
      _tell(last);
    }
    _next = _tick + (_misses < _patience ? _everySeconds : _seldomSeconds);
  }

  MyHelp? get _call => switch (help.read()) {
    final call? when !call.ended && !call.lost => call,
    _ => null,
  };

  void _found(TrackPoint fix) {
    _misses = 0;
    _tell(fix);
  }

  void _missed(TrackPoint? best) {
    _misses++;
    if (best != null && (best.accuracy ?? 0) <= _roughM && _news(best)) _tell(best);
  }

  /// Whether [fix] says more than the call does.
  bool _news(TrackPoint fix) {
    final told = _call?.place;
    final unsure = fix.accuracy ?? 0;
    return told == null || distanceM(told, fix.geo) > (unsure > _movedM ? unsure : _movedM);
  }

  void _tell(TrackPoint fix) {
    // It may have ended while the GPS was looking.
    if (_call == null) return;
    // Friends go by the newest position, which else may be one from before.
    if (recorder.status != RecorderStatus.recording) sharer.share(fix);
    if (_news(fix)) help.correct(fix.geo, fix.accuracy);
  }
}
