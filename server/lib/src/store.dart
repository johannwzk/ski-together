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

  Object? read() {
    if (!_file.existsSync()) return null;
    try {
      return jsonDecode(_file.readAsStringSync());
    } on FormatException {
      // Keep the unreadable file for a look and start fresh instead of refusing to run.
      _file.renameSync('${_file.path}.damaged');
      stderr.writeln('Could not read ${_file.path}, moved it aside.');
      return null;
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
    } on FileSystemException catch (e) {
      stderr.writeln('Could not save ${_file.path}: ${e.osError?.message ?? e.message}');
      save(content);
    }
  }

  void close() {
    flush();
    _timer?.cancel();
  }
}
