import 'models.dart';

/// One `<trk>` of a GPX file; its segments are joined.
class GpxTrack {
  const GpxTrack({this.name, required this.points});

  final String? name;
  final List<TrackPoint> points;
}

/// Reads GPX 1.0 and 1.1 as written by real apps: any namespace prefix, missing
/// elevations, speed as a plain tag or in an extension.
///
/// Points without a usable position are skipped. Missing times are interpolated
/// between their neighbours; tracks without any time are left out because
/// nothing can be computed from them. Throws [FormatException] when the text is
/// not GPX or holds no usable track.
List<GpxTrack> parseGpx(String xml) => _GpxReader(xml).read();

/// Our own namespace keeps barometer and accuracy when a day is exported and
/// imported again. Other programs ignore it.
const _skiNs = 'urn:ski-together:gpx:1';
const _tpxNs = 'http://www.garmin.com/xmlschemas/TrackPointExtension/v2';

/// Writes GPX 1.1 with the GPS speed in Garmin's widely read extension.
String writeGpx(String name, List<TrackPoint> points) {
  final out = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln('<gpx version="1.1" creator="Ski Together" '
        'xmlns="http://www.topografix.com/GPX/1/1" '
        'xmlns:gpxtpx="$_tpxNs" xmlns:ski="$_skiNs">')
    ..writeln('<trk><name>${_escape(name)}</name><trkseg>');
  for (final p in points) {
    out.write('<trkpt lat="${p.lat.toStringAsFixed(7)}" lon="${p.lon.toStringAsFixed(7)}">');
    if (p.ele != null) out.write('<ele>${_number(p.ele!, 2)}</ele>');
    out.write('<time>${p.time.toUtc().toIso8601String()}</time>');
    if (p.speed != null || p.accuracy != null || p.pressure != null) {
      out.write('<extensions>');
      if (p.speed != null) {
        out.write('<gpxtpx:TrackPointExtension><gpxtpx:speed>${_number(p.speed!, 2)}'
            '</gpxtpx:speed></gpxtpx:TrackPointExtension>');
      }
      if (p.accuracy != null) {
        out.write('<ski:accuracy>${_number(p.accuracy!, 1)}</ski:accuracy>');
      }
      if (p.pressure != null) {
        out.write('<ski:pressure>${_number(p.pressure!, 3)}</ski:pressure>');
      }
      out.write('</extensions>');
    }
    out.writeln('</trkpt>');
  }
  out.writeln('</trkseg></trk>\n</gpx>');
  return out.toString();
}

String _number(double v, int digits) => v.toStringAsFixed(digits);

String _escape(String s) =>
    s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

final _entity = RegExp(r'&(#x?[0-9a-fA-F]+|\w+);');

String _unescape(String s) {
  if (!s.contains('&')) return s;
  const named = {'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'"};
  return s.replaceAllMapped(_entity, (m) {
    final e = m[1]!;
    if (!e.startsWith('#')) return named[e] ?? m[0]!;
    final code = e.startsWith('#x')
        ? int.tryParse(e.substring(2), radix: 16)
        : int.tryParse(e.substring(1));
    return code == null || code > 0x10FFFF ? m[0]! : String.fromCharCode(code);
  });
}

class _RawPoint {
  _RawPoint(this.lat, this.lon);

  final double lat, lon;
  double? ele, speed, accuracy, pressure;
  DateTime? time;
}

/// A single pass over the text. A full XML tree of a long day would need many
/// times the file's size in memory, and we only care about a handful of tags.
class _GpxReader {
  _GpxReader(this.xml);

  final String xml;
  final _tracks = <GpxTrack>[];
  final _path = <String>[];
  String? _trackName;
  List<_RawPoint>? _track;
  _RawPoint? _point;
  var _sawGpx = false;

  List<GpxTrack> read() {
    var i = 0;
    var textStart = 0;
    var cdata = '';
    while (true) {
      i = xml.indexOf('<', i);
      if (i < 0) break;
      if (xml.startsWith('<!--', i)) {
        i = _after('-->', i);
        textStart = i;
        continue;
      }
      if (xml.startsWith('<![CDATA[', i)) {
        final end = _after(']]>', i);
        if (end - 3 >= i + 9) cdata += xml.substring(i + 9, end - 3);
        i = textStart = end;
        continue;
      }
      if (xml.startsWith('<?', i) || xml.startsWith('<!', i)) {
        i = textStart = _after('>', i);
        continue;
      }
      final close = _tagEnd(i);
      if (xml.codeUnitAt(i + 1) == 0x2F) {
        final text = cdata.isNotEmpty ? cdata : _unescape(xml.substring(textStart, i)).trim();
        _close(_localName(i + 2, close), text);
      } else {
        final name = _localName(i + 1, close);
        _open(name, i, close);
        if (xml.codeUnitAt(close - 1) == 0x2F) _close(name, '');
      }
      cdata = '';
      i = textStart = close + 1;
    }
    if (!_sawGpx) throw const FormatException('Not a GPX file');
    // A file cut off in the middle (full disk, dead battery) still counts.
    _finishTrack();
    if (_tracks.isEmpty) throw const FormatException('No track with times in this GPX file');
    return _tracks;
  }

  int _after(String end, int from) {
    final i = xml.indexOf(end, from);
    return i < 0 ? xml.length : i + end.length;
  }

  /// Index of the `>` ending the tag at [from]; quotes may contain a `>`.
  int _tagEnd(int from) {
    var quote = 0;
    for (var i = from + 1; i < xml.length; i++) {
      final c = xml.codeUnitAt(i);
      if (quote != 0) {
        if (c == quote) quote = 0;
      } else if (c == 0x22 || c == 0x27) {
        quote = c;
      } else if (c == 0x3E) {
        return i;
      }
    }
    if (!_sawGpx) throw const FormatException('Not a GPX file');
    return xml.length - 1;
  }

  String _localName(int from, int end) {
    var start = from, i = from;
    for (; i < end; i++) {
      final c = xml.codeUnitAt(i);
      if (c == 0x3A) start = i + 1;
      if (c <= 0x20 || c == 0x2F) break;
    }
    return xml.substring(start, i);
  }

  static final _attribute = RegExp(r'''([\w:.-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''');

  void _open(String name, int from, int end) {
    _path.add(name);
    switch (name) {
      case 'gpx':
        _sawGpx = true;
      case 'trk':
        _finishTrack();
        _track = [];
        _trackName = null;
      case 'trkpt':
        _point = null;
        double? lat, lon;
        for (final m in _attribute.allMatches(xml.substring(from, end))) {
          if (m[1] == 'lat') lat = _parse(m[2] ?? m[3]!);
          if (m[1] == 'lon') lon = _parse(m[2] ?? m[3]!);
        }
        if (lat != null && lon != null && lat.abs() <= 90 && lon.abs() <= 180) {
          _point = _RawPoint(lat, lon);
        }
    }
  }

  void _close(String name, String text) {
    // Unclosed inner tags are dropped together with the one that closes here.
    final at = _path.lastIndexOf(name);
    if (at < 0) return;
    _path.length = at;
    final parent = at == 0 ? '' : _path.last;
    final p = _point;
    switch (name) {
      case 'trk':
        _finishTrack();
      case 'trkpt':
        if (p != null) (_track ??= []).add(p);
        _point = null;
      case 'name' when parent == 'trk':
        if (text.isNotEmpty) _trackName = text;
      case 'ele' when parent == 'trkpt':
        p?.ele = _parse(text);
      case 'time' when parent == 'trkpt':
        p?.time = _parseTime(text);
      case 'speed':
        final v = _parse(text);
        if (v != null && v >= 0) p?.speed = v;
      case 'accuracy':
        p?.accuracy = _parse(text);
      case 'pressure':
        p?.pressure = _parse(text);
    }
  }

  static double? _parse(String text) {
    final v = double.tryParse(text) ?? double.tryParse(text.replaceFirst(',', '.'));
    return v != null && v.isFinite ? v : null;
  }

  static final _zone = RegExp(r'(?:[zZ]|[+-]\d\d(?::?\d\d)?)$');

  static DateTime? _parseTime(String text) {
    if (text.length < 10) return null;
    // GPX times are UTC; without a zone Dart would read them as local time.
    final hasZone = text.endsWith('Z') || (text.length > 11 && _zone.hasMatch(text.substring(11)));
    return DateTime.tryParse(hasZone ? text : '${text}Z')?.toUtc();
  }

  void _finishTrack() {
    final raw = _track;
    _track = null;
    if (raw == null) return;
    _fillTimes(raw);
    final points = [
      for (final p in raw)
        if (p.time != null)
          TrackPoint(
            time: p.time!,
            lat: p.lat,
            lon: p.lon,
            ele: p.ele,
            speed: p.speed,
            accuracy: p.accuracy,
            pressure: p.pressure,
          ),
    ];
    if (points.isNotEmpty) _tracks.add(GpxTrack(name: _trackName, points: points));
  }

  static void _fillTimes(List<_RawPoint> raw) {
    var before = -1;
    for (var i = 0; i < raw.length; i++) {
      final end = raw[i].time;
      if (end == null) continue;
      if (before >= 0 && i - before > 1) {
        final start = raw[before].time!;
        final step = end.difference(start) ~/ (i - before);
        for (var j = before + 1; j < i; j++) {
          raw[j].time = start.add(step * (j - before));
        }
      }
      before = i;
    }
  }
}
