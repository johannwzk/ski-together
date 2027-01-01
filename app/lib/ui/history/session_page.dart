import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/header_title.dart';
import '../common/hideable.dart';
import '../common/section.dart';
import '../day/segment_list.dart';
import '../day/segment_page.dart';
import '../day/time_split.dart';
import '../day/timeline_bar.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import 'day_track.dart';
import 'edit/day_menu.dart';
import 'fast_ride.dart';
import 'fast_stretch.dart';
import 'notes/day_notes.dart';
import 'numbers.dart';
import 'recap/share_day.dart';
import 'simple_day.dart';
import 'track_charts.dart';
import 'track_view.dart';

/// Opens a day, [atTopSpeed] with the place of its top speed on the map.
Future<void> openSession(BuildContext context, String id, {bool atTopSpeed = false}) =>
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => SessionPage(id: id, atTopSpeed: atTopSpeed),
      ),
    );

/// Everything about one recorded or imported day.
class SessionPage extends StatefulWidget {
  const SessionPage({super.key, required this.id, this.atTopSpeed = false});

  final String id;
  final bool atTopSpeed;

  @override
  State<SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends State<SessionPage> {
  Future<SessionDetail?>? _detail;

  /// The moment chosen with the slider or in the charts.
  final _cursor = ValueNotifier(0.0);
  DayTrack? _track;

  /// The fast stretch the map shows; null for the whole day.
  final _stretch = ValueNotifier<FastStretch?>(null);

  /// Start and end of the day that is shown.
  (DateTime, DateTime)? _span;

  @override
  void initState() {
    super.initState();
    _stretch.addListener(() {
      if (_stretch.value case final stretch?) _cursor.value = stretch.at;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _detail ??= _load();
  }

  Future<SessionDetail?> _load() async {
    final day = await context.services.sessions.load(widget.id);
    if (day == null || !mounted) return day;
    _span = (day.summary.start, day.summary.end);
    final first = _track == null;
    final track = _track = DayTrack(day.points, day.segments, heights: day.heights);
    _cursor.value = 0;
    _stretch.value = first && widget.atTopSpeed ? topSpeed(track) : null;
    return day;
  }

  /// Loads the day again after it was cut.
  void _follow(SessionSummary? now) {
    if (now == null || _span == null || _span == (now.start, now.end)) return;
    _span = null;
    _detail = _load();
  }

  @override
  void dispose() {
    _cursor.dispose();
    _stretch.dispose();
    super.dispose();
  }

  Future<void> _share() async {
    final day = await _detail;
    if (day != null && mounted) await shareDay(context, day);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: context.services.sessions.sessions,
    builder: (context, all, _) {
      final summary = all.where((s) => s.id == widget.id).firstOrNull;
      _follow(summary);
      final name = summary == null ? '' : dayTitle(summary);
      return Scaffold(
        appBar: AppBar(
          title: HeaderTitle(name, below: summary == null ? null : context.fmt.date(summary.start)),
          actions: [
            IconButton(
              tooltip: S.shareDay,
              onPressed: _share,
              icon: const Icon(Icons.ios_share_rounded),
            ),
            if (summary != null) DayMenu(day: summary),
          ],
        ),
        body: FutureBuilder(
          future: _detail,
          builder: (context, loaded) => switch (loaded) {
            AsyncSnapshot(:final data?) => KeyedSubtree(
              key: ObjectKey(data),
              child: _content(context, data, summary ?? data.summary),
            ),
            AsyncSnapshot(connectionState: ConnectionState.done) => Center(
              child: Text(S.sessionMissing),
            ),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      );
    },
  );

  Widget _content(BuildContext context, SessionDetail day, SessionSummary now) {
    final track = _track!;
    if (context.simple) return SimpleDay(day: now, track: track, cursor: _cursor);
    void open(int index) => openSegment(context, track, index);
    final hasRuns = day.segments.any((s) => s.kind == SegmentKind.run);
    final hasTrack = track.profile.length > 1;
    final hasTimeline = day.segments.isNotEmpty && context.shows(ShownPart.timeline);
    final details = ListView(
      children: [
        Numbers(day: day),
        DayNotes(day: now),
        if (hasTimeline)
          Hideable(
            ShownPart.timeline,
            child: Section(
              title: S.dayTimeline,
              child: TimelineBar(segments: day.segments, onTap: open),
            ),
          ),
        if (hasTrack && context.shows(ShownPart.charts))
          Hideable(
            ShownPart.charts,
            child: Section(
              title: S.chartTitle,
              child: TrackCharts(day: track, cursor: _cursor),
            ),
          ),
        if (context.shows(ShownPart.time))
          Hideable(
            ShownPart.time,
            child: Section(
              title: S.time,
              child: TimeSplit(stats: day.summary.stats),
            ),
          ),
        if (hasRuns && context.shows(ShownPart.fastest))
          Hideable(
            ShownPart.fastest,
            child: Section(
              title: S.fastRide,
              padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
              child: FastRide(day: track, chosen: _stretch),
            ),
          ),
        if (hasTimeline)
          Hideable(
            ShownPart.timeline,
            child: Section(
              title: S.runsAndLifts,
              padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
              child: SegmentList(segments: day.segments, onTap: open, newestFirst: false),
            ),
          ),
      ],
    );
    return hasTrack
        ? TrackView(day: track, cursor: _cursor, stretch: _stretch, onOpen: open, child: details)
        : details;
  }
}
