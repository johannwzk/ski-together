import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ski_core/ski_core.dart';
import 'package:skitogether/app_api.dart';
import 'package:skitogether/data/database.dart';
import 'package:skitogether/group/group_notices.dart';
import 'package:skitogether/recording/position_source.dart';

/// A folder that is gone after the test.
Directory tempDir() {
  final dir = Directory.systemTemp.createTempSync('ski-test');
  addTearDown(() => dir.deleteSync(recursive: true));
  return dir;
}

AppDb openDb(String path) {
  final db = AppDb.open(path);
  addTearDown(db.close);
  return db;
}

final t0 = DateTime.utc(2026, 1, 10, 9);

/// Point [i] seconds after [t0], moving north at [speed].
TrackPoint fix(int i, {double speed = 8, double accuracy = 4}) => TrackPoint(
  time: t0.add(Duration(seconds: i)),
  lat: 45 + i * speed / 111195,
  lon: 1,
  ele: 2000 - i * speed * 0.2,
  speed: speed,
  accuracy: accuracy,
);

/// One run down a slope, in turns and at changing speed as people ski.
List<TrackPoint> skiRun(int seconds) {
  var x = 0.0, y = 0.0, down = 0.0;
  return [
    for (var i = 0; i < seconds; i++)
      () {
        final speed = 9 * (0.85 + 0.3 * sin(i / 17));
        final heading = 0.7 * sin(i / 3.5);
        x += speed * sin(heading);
        y += speed * cos(heading);
        down += speed * 0.2;
        return TrackPoint(
          time: t0.add(Duration(seconds: i)),
          lat: 45 - y / 111195,
          lon: 1 + x / 78626,
          ele: 2500 - down,
          speed: speed,
          accuracy: 4,
        );
      }(),
  ];
}

/// Waits until [view] shows what is [wanted].
Future<void> until(ValueListenable<GroupView> view, bool Function(GroupView) wanted) async {
  if (wanted(view.value)) return;
  final done = Completer<void>();
  void check() {
    if (wanted(view.value) && !done.isCompleted) done.complete();
  }

  view.addListener(check);
  await done.future.timeout(const Duration(seconds: 15));
  view.removeListener(check);
}

Matcher fails(String code) => throwsA(isA<GroupException>().having((e) => e.code, 'code', code));

class FakeGps implements PositionSource {
  StreamController<TrackPoint>? _out;

  /// How often the GPS was turned on.
  int starts = 0;
  bool get on => _out != null;

  @override
  Stream<TrackPoint> fixes() {
    late final StreamController<TrackPoint> out;
    out = StreamController(
      sync: true,
      onListen: () {
        starts++;
        _out = out;
      },
      onCancel: () {
        if (_out == out) _out = null;
      },
    );
    return out.stream;
  }

  void emit(TrackPoint p) => _out?.add(p);
  void fail() => _out?.addError('gps');
}

/// Writes down the titles of the notices, quiet ones about the meeting point in
/// brackets, "-" for taken away.
class ToldNotices implements GroupNotices {
  final List<String> told = [];

  @override
  void show(GroupNotice n) => told.add(switch (n.kind) {
    GroupNoticeKind.meet => n.title,
    GroupNoticeKind.meetCancelled => '(${n.title})',
    _ => '${n.memberId ?? 'me'} ${n.kind.name}: ${n.title}',
  });

  @override
  void clear(GroupNoticeKind kind, {String? memberId}) =>
      told.add(kind == GroupNoticeKind.meet ? '-' : '${memberId ?? 'me'} ${kind.name}: -');
}
