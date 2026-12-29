import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/section.dart';
import '../day/segment_list.dart';
import '../day/segment_page.dart';
import '../day/time_split.dart';
import '../day/timeline_bar.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'edit/day_menu.dart';
import 'fast_ride.dart';
import 'notes/day_notes.dart';
import 'numbers.dart';
import 'recap/share_day.dart';
import 'session_map.dart';
import 'track_charts.dart';

/// Everything about one recorded or imported day.
class SessionPage extends StatefulWidget {
  const SessionPage({super.key, required this.id});

  final String id;

  @override
  State<SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends State<SessionPage> {
  Future<SessionDetail?>? _detail;

  /// Where the finger is on the chart, shown on the map.
  final _marked = ValueNotifier<GeoPoint?>(null);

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
    _marked.value = null;
    _detail = _load();
  }

  @override
  void dispose() {
    _marked.dispose();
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
          backgroundColor: context.colors.surface,
          toolbarHeight: 72,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name),
              if (summary != null)
                Text(context.fmt.date(summary.start), style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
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
    void open(int index) =>
        openSegment(context, segments: day.segments, points: day.points, index: index);
    final hasRuns = day.segments.any((s) => s.kind == SegmentKind.run);
    return LayoutBuilder(
      builder: (context, box) => Column(
        children: [
          SizedBox(
            height: box.maxHeight * 0.42,
            child: SessionMap(day: day, marked: _marked),
          ),
          Expanded(
            child: ListView(
              children: [
                Section(child: Numbers(day: day)),
                DayNotes(day: now),
                Section(
                  title: S.time,
                  child: TimeSplit(stats: day.summary.stats),
                ),
                if (day.points.length > 2)
                  Section(
                    title: S.chartTitle,
                    child: TrackCharts(points: day.points, marked: _marked),
                  ),
                if (hasRuns)
                  Section(
                    title: S.fastRide,
                    child: FastRide(day: day),
                  ),
                if (day.segments.isNotEmpty)
                  Section(
                    title: S.dayTimeline,
                    padding: const EdgeInsets.fromLTRB(0, 18, 0, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                          child: TimelineBar(segments: day.segments),
                        ),
                        SegmentList(segments: day.segments, onTap: open, newestFirst: false),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
