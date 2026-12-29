import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// A JSON file that is replaced as a whole, so a crash never leaves half a file.
/// Saves are delayed a little to bundle changes; [close] writes what is pending.
class JsonFile {
  JsonFile(String path, {this.delay = const Duration(seconds: 2)}) : _file = File(path);

  final File _file;
  final Duration delay;
  Timer? _timer;
  Object? Function()? _pending;
  bool _failing = false;

  /// Passes on what was saved, if anything.
  void load(void Function(Map<String, Object?> json) use) {
    if (!_file.existsSync()) return;
    try {
      use((jsonDecode(_file.readAsStringSync()) as Map).cast());
    } on Object catch (e) {
      if (e is FileSystemException) rethrow;
      // Keep the unreadable file for a look and start fresh instead of refusing to run.
      _file.renameSync('${_file.path}.damaged');
      stderr.writeln('Could not read ${_file.path}, moved it aside.');
    }
  }

  void save(Object? Function() content) {
    _pending = content;
    _timer ??= Timer(delay, flush);
  }

  void flush() {
    _timer?.cancel();
    _timer = null;
    final content = _pending;
    if (content == null) return;
    _pending = null;
    try {
      final temp = File('${_file.path}.new')
        ..writeAsStringSync(jsonEncode(content()), flush: true);
      temp.renameSync(_file.path);
      _failing = false;
    } on FileSystemException catch (e) {
      // It tries again until it works; saying so once is enough.
      if (!_failing) {
        stderr.writeln('Could not save ${_file.path}: ${e.osError?.message ?? e.message}');
      }
      _failing = true;
      save(content);
    }
  }

  void close() {
    flush();
    _timer?.cancel();
  }
}
