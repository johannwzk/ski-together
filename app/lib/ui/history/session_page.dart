import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/header_title.dart';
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
import 'notes/day_notes.dart';
import 'numbers.dart';
import 'recap/share_day.dart';
import 'simple_day.dart';
import 'track_charts.dart';
import 'track_view.dart';

Future<void> openSession(BuildContext context, String id) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SessionPage(id: id)));

/// Everything about one recorded or imported day.
class SessionPage extends StatefulWidget {
  const SessionPage({super.key, required this.id});

  final String id;

  @override
  State<SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends State<SessionPage> {
  Future<SessionDetail?>? _detail;

  /// The moment chosen with the slider or in the charts.
  final _cursor = ValueNotifier(0.0);
  DayTrack? _track;

  /// Start and end of the day that is shown.
  (DateTime, DateTime)? _span;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _detail ??= _load();
  }

  Future<SessionDetail?> _load() async {
    final day = await context.services.sessions.load(widget.id);
    if (day != null) _span = (day.summary.start, day.summary.end);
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
    // Until a cut day is loaded, the page still shows it as it was.
    if (!identical(_track?.points, day.points)) {
      _track = DayTrack(day.points, day.segments);
      _cursor.value = 0;
    }
    final track = _track!;
    if (context.simple) return SimpleDay(day: now, track: track, cursor: _cursor);
    void open(int index) => openSegment(context, track, index);
    final hasRuns = day.segments.any((s) => s.kind == SegmentKind.run);
    final hasTrack = track.profile.length > 1;
    final details = ListView(
      children: [
        Section(child: Numbers(day: day)),
        DayNotes(day: now),
        if (day.segments.isNotEmpty)
          Section(
            title: S.dayTimeline,
            child: TimelineBar(segments: day.segments, onTap: open),
          ),
        if (hasTrack)
          Section(
            title: S.chartTitle,
            child: TrackCharts(day: track, cursor: _cursor),
          ),
        Section(
          title: S.time,
          child: TimeSplit(stats: day.summary.stats),
        ),
        if (hasRuns)
          Section(
            title: S.fastRide,
            child: FastRide(day: day),
          ),
        if (day.segments.isNotEmpty)
          Section(
            title: S.runsAndLifts,
            padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
            child: SegmentList(segments: day.segments, onTap: open, newestFirst: false),
          ),
      ],
    );
    return hasTrack
        ? TrackView(day: track, cursor: _cursor, onOpen: open, child: details)
        : details;
  }
}
