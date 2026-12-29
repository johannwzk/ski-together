/// Decides when a still map has to be drawn once more.
///
/// A texture view shows a still map one frame late (flutter-maplibre-gl #1258):
/// what is finished last would only appear with the next change. Drawing once
/// more ends with the same "everything is loaded" as any other frame, so this
/// also makes sure that a map nobody changes comes to rest.
class LastPicture {
  /// The map can say that all is loaded before it has read what was just sent.
  static const mostPerChange = 4;

  int _left = 0;
  bool _own = false;

  /// The map got new data, another style or another place to show.
  void changed() {
    _left = mostPerChange;
    _own = false;
  }

  /// The map has loaded everything. Whether to draw it once more.
  bool loaded() {
    if (_own || _left == 0) return _own = false;
    _left--;
    return _own = true;
  }
}
