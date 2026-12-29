import '../app_api.dart';

/// Why no usable position arrives, when that is for a person to change: with only
/// the rough location allowed or location switched off, recording would go on all
/// day and save nothing.
class BlockedPositions {
  BlockedPositions({required this.find, required this.onChange});

  final Future<RecordingIssue?> Function() find;
  final void Function() onChange;

  RecordingIssue? issue;
  bool _looking = false;

  /// To be called now and then while recording.
  Future<void> look({required bool gpsOk}) async {
    if (_looking) return;
    _looking = true;
    var found = issue;
    try {
      found = gpsOk ? null : await find();
    } catch (_) {
      // Recording must not depend on the answer.
    } finally {
      _looking = false;
    }
    if (found == issue) return;
    issue = found;
    onChange();
  }
}
