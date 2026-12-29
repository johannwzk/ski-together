import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import 'database.dart';

typedef NamedBytes = ({String name, Uint8List bytes});

/// Tracks of one file that are this close together are one day with breaks.
const _sameDayGap = Duration(hours: 6);

/// Reads GPX files, also inside zip archives, into [db].
ImportResult importFiles(AppDb db, List<NamedBytes> files) {
  var imported = 0, duplicates = 0;
  final failed = <String>[];
  for (final file in files) {
    for (final (:name, :bytes) in _unpack(file, failed)) {
      try {
        // Some programs write a byte order mark or stray non-UTF-8 bytes.
        final text = utf8.decode(bytes, allowMalformed: true).replaceFirst('\uFEFF', '');
        final sessions = sessionsOf(parseGpx(text), p.basenameWithoutExtension(name));
        if (sessions.isEmpty) failed.add(name);
        for (final s in sessions) {
          final start = s.points.first.time, end = s.points.last.time;
          if (db.hasSessionLike(start, end)) {
            duplicates++;
            continue;
          }
          db.addFinishedSession(name: s.name!, points: s.points);
          imported++;
        }
      } catch (_) {
        failed.add(name);
      }
    }
  }
  return ImportResult(imported: imported, duplicates: duplicates, failed: failed);
}

Iterable<NamedBytes> _unpack(NamedBytes file, List<String> failed) {
  final b = file.bytes;
  final isZip = b.length > 4 && b[0] == 0x50 && b[1] == 0x4b && b[2] == 3 && b[3] == 4;
  if (!isZip) return [file];
  try {
    return [
      for (final entry in ZipDecoder().decodeBytes(b))
        if (entry.isFile &&
            entry.name.toLowerCase().endsWith('.gpx') &&
            // Folders like __MACOSX hold no tracks, only copies of attributes.
            !p.basename(entry.name).startsWith('.'))
          (name: p.basename(entry.name), bytes: entry.content),
    ];
  } catch (_) {
    failed.add(file.name);
    return const [];
  }
}

/// Joins tracks that belong to one day and brings points into order.
List<GpxTrack> sessionsOf(List<GpxTrack> tracks, String fallbackName) {
  final sorted = tracks.where((t) => t.points.isNotEmpty).toList()
    ..sort((a, b) => a.points.first.time.compareTo(b.points.first.time));
  final result = <GpxTrack>[];
  for (final track in sorted) {
    final previous = result.lastOrNull;
    final joins = previous != null &&
        track.points.first.time.difference(previous.points.last.time) < _sameDayGap;
    final points = joins ? previous.points : <TrackPoint>[];
    for (final p in track.points) {
      if (points.isEmpty || p.time.isAfter(points.last.time)) points.add(p);
    }
    if (!joins) {
      final name = track.name?.trim() ?? '';
      result.add(GpxTrack(name: name.isEmpty ? fallbackName : name, points: points));
    }
  }
  return result;
}
