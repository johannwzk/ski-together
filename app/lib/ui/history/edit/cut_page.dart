import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../../app_api.dart';
import '../../common/busy_button.dart';
import '../../common/measure_text.dart';
import '../../common/sheets.dart';
import '../../format.dart';
import '../../map/map_scene.dart';
import '../../map/ski_map_view.dart';
import '../../services.dart';
import '../../strings.dart';
import '../../theme/colors.dart';
import 'track_scrubber.dart';

const _minute = Duration(minutes: 1);

/// Sets where a day starts and ends, or with [split] where the second day starts. Closes with
/// what undoes the change.
class CutPage extends StatefulWidget {
  const CutPage({super.key, required this.day, this.split = false});

  final SessionDetail day;
  final bool split;

  @override
  State<CutPage> createState() => _CutPageState();
}

class _CutPageState extends State<CutPage> {
  /// All that can be chosen from: when cutting also what was cut off before.
  List<TrackPoint>? _all;
  late List<DateTime> _handles;
  late final _snaps = [
    for (final s in widget.day.segments)
      if (s.kind != SegmentKind.rest) ...[s.start, s.end],
  ];

  /// The handle being pulled, shown on the map.
  int? _held;
  var _track = const <TrackLine>[];
  bool? _dark;

  SessionDetail get _day => widget.day;
  DateTime get _first => _all!.first.time;
  DateTime get _last => _all!.last.time;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_all == null) _load();
    if (_dark != context.isDark && _all != null) _draw();
  }

  Future<void> _load() async {
    final all = widget.split
        ? _day.points
        : await context.services.sessions.wholeTrack(_day.summary.id);
    if (!mounted) return;
    setState(() {
      _all = all.length < 2 ? _day.points : all;
      _handles = widget.split ? [splitSuggestion(_day)] : _cutSuggestion();
      _draw();
    });
  }

  List<DateTime> _cutSuggestion() {
    final points = _day.points;
    final wasCut = points.first.time != _first || points.last.time != _last;
    final skiing = wasCut ? null : skiingPart(_day);
    return [skiing?.$1 ?? points.first.time, skiing?.$2 ?? points.last.time];
  }

  /// The colour of each part between the handles, null for what goes away.
  List<Color?> get _colors =>
      widget.split ? [context.colors.run, memberColor(_second)] : [null, context.colors.run, null];

  void _draw() {
    _dark = context.isDark;
    final c = context.colors;
    final edges = [_first, ..._handles, _last];
    final step = math.max(1, _all!.length ~/ 1500);
    _track = [
      // What goes away lies below.
      for (final away in const [true, false])
        for (final (i, color) in _colors.indexed)
          if ((color == null) == away)
            TrackLine(
              [
                for (var k = 0; k < _all!.length; k += step)
                  if (!_all![k].time.isBefore(edges[i]) && !_all![k].time.isAfter(edges[i + 1]))
                    _all![k].geo,
              ],
              color ?? c.lift,
              casing: c.surface,
              width: away ? 0.9 : 1.6,
            ),
    ];
  }

  void _move(int handle, DateTime to) {
    final low = handle == 0
        ? (widget.split ? _first.add(_minute) : _first)
        : _handles[handle - 1].add(_minute);
    final high = handle == _handles.length - 1
        ? (widget.split ? _last.subtract(_minute) : _last)
        : _handles[handle + 1].subtract(_minute);
    if (low.isAfter(high)) return;
    setState(() {
      _held = handle;
      _handles[handle] = to.isBefore(low)
          ? low
          : to.isAfter(high)
          ? high
          : to;
    });
  }

  /// To the next full minute.
  void _step(int handle, int by) {
    const minute = Duration.millisecondsPerMinute;
    final t = _handles[handle].millisecondsSinceEpoch;
    final to = by > 0 ? (t ~/ minute + 1) * minute : ((t - 1) ~/ minute) * minute;
    _move(handle, DateTime.fromMillisecondsSinceEpoch(to, isUtc: true));
    setState(_draw);
  }

  GeoPoint? get _marked {
    final held = _held;
    if (held == null) return null;
    var lo = 0, hi = _all!.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) ~/ 2;
      _all![mid].time.isBefore(_handles[held]) ? lo = mid + 1 : hi = mid;
    }
    return _all![lo].geo;
  }

  bool get _isWhole => _handles.first == _first && _handles.last == _last;

  /// Whether there is anything to save.
  bool get _changes =>
      widget.split ||
      _handles.first != _day.points.first.time ||
      _handles.last != _day.points.last.time;

  Future<void> _save() async {
    final sessions = context.services.sessions;
    final id = _day.summary.id;
    Undo? undo;
    try {
      undo = widget.split
          ? await sessions.split(id, _handles.single)
          : await sessions.cut(id, _handles.first, _handles.last);
    } on Exception {
      // Said below.
    }
    if (!mounted) return;
    undo == null ? showMessage(context, S.editFailed) : Navigator.pop(context, undo);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final all = _all;
    return Scaffold(
      backgroundColor: c.surface,
      appBar: AppBar(title: Text(widget.split ? S.splitTitle : S.cutTitle)),
      body: all == null
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              top: false,
              child: Column(
                children: [
                  Expanded(
                    child: SkiMapView(
                      initialFit: [for (var i = 0; i < all.length; i += 10) all[i].geo],
                      padding: const EdgeInsets.all(28),
                      faded: true,
                      scene: MapScene(
                        skiMap: context.services.mapData.view.value.map,
                        track: _track,
                        me: _marked,
                        meColor: context.settings.color,
                      ),
                    ),
                  ),
                  Divider(height: 1, color: c.line),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                      child: _tools(context, all),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _tools(BuildContext context, List<TrackPoint> all) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.split)
        Center(
          child: _TimeStepper(
            label: S.splitAt,
            time: _handles.single,
            onStep: (by) => _step(0, by),
            wide: true,
          ),
        )
      else
        Row(
          children: [
            for (final (i, label) in [S.cutStart, S.cutEnd].indexed) ...[
              if (i > 0) const SizedBox(width: 16),
              Expanded(
                child: _TimeStepper(label: label, time: _handles[i], onStep: (by) => _step(i, by)),
              ),
            ],
          ],
        ),
      const SizedBox(height: 16),
      TrackScrubber(
        points: all,
        handles: _handles,
        colors: _colors,
        snaps: _snaps,
        onMoved: _move,
        onDone: () => setState(_draw),
      ),
      const SizedBox(height: 14),
      Text(
        widget.split ? S.splitText : S.cutText,
        style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: context.colors.soft),
      ),
      const SizedBox(height: 14),
      if (!widget.split) ...[
        // Its place is always kept: otherwise the buttons above would move away under the finger
        // with the first tap, and the second would hit something else.
        Visibility(
          visible: !_isWhole,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: OutlinedButton(
            onPressed: () => setState(() {
              _handles = [_first, _last];
              _held = null;
              _draw();
            }),
            child: Text(S.cutWhole),
          ),
        ),
        const SizedBox(height: 10),
      ],
      BusyButton(label: widget.split ? S.splitSave : S.save, onPressed: _changes ? _save : null),
    ],
  );
}

/// The second day: well apart from the yellow of the first.
const _second = 0x1E88E5;

/// A time in large digits, to be moved by minutes.
class _TimeStepper extends StatelessWidget {
  const _TimeStepper({
    required this.label,
    required this.time,
    required this.onStep,
    this.wide = false,
  });

  final String label;
  final DateTime time;
  final void Function(int by) onStep;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final text = context.fmt.time(time);
    Widget button(int by) => IconButton.outlined(
      tooltip: '$label: ${by < 0 ? S.minuteEarlier : S.minuteLater}',
      onPressed: () => onStep(by),
      style: IconButton.styleFrom(
        minimumSize: const Size(56, 48),
        side: BorderSide(color: context.colors.line, width: 1.5),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
      ),
      icon: Icon(by < 0 ? Icons.remove_rounded : Icons.add_rounded, color: context.colors.ink),
    );
    final number = Semantics(liveRegion: true, child: Stat(label, Measure(text), size: 40));
    return wide
        ? Row(
            children: [
              Expanded(child: number),
              button(-1),
              const SizedBox(width: 10),
              button(1),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              number,
              const SizedBox(height: 8),
              Row(children: [button(-1), const SizedBox(width: 10), button(1)]),
            ],
          );
  }
}

/// From the first to the last lift or run, when a good while at an end is something else.
(DateTime, DateTime)? skiingPart(SessionDetail day) {
  final skiing = day.segments.where((s) => s.kind != SegmentKind.rest);
  if (skiing.isEmpty) return null;
  final from = skiing.first.start, to = skiing.last.end;
  const notable = Duration(minutes: 5);
  final before = from.difference(day.points.first.time),
      after = day.points.last.time.difference(to);
  if (before < notable && after < notable) return null;
  return (
    before < notable ? day.points.first.time : from,
    after < notable ? day.points.last.time : to,
  );
}

/// The end of the longest break, or of the longest time without any point.
DateTime splitSuggestion(SessionDetail day) {
  final points = day.points;
  var longest = Duration.zero;
  DateTime? at;
  void consider(DateTime from, DateTime to) {
    // A break at an end of the day leaves nothing to split off.
    if (from == points.first.time || to == points.last.time) return;
    if (to.difference(from) > longest) {
      longest = to.difference(from);
      at = to;
    }
  }

  for (final s in day.segments) {
    if (s.kind == SegmentKind.rest) consider(s.start, s.end);
  }
  for (var i = 1; i < points.length; i++) {
    consider(points[i - 1].time, points[i].time);
  }
  final start = points.first.time;
  return at ?? start.add(points.last.time.difference(start) ~/ 2);
}
