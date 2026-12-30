import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/busy_button.dart';
import '../common/header_title.dart';
import '../common/section.dart';
import '../common/sheets.dart';
import '../day/segment_list.dart';
import '../day/segment_page.dart';
import '../day/time_split.dart';
import '../day/timeline_bar.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import 'day_track.dart';
import 'fast_ride.dart';
import 'numbers.dart';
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _detail ??= context.services.sessions.load(widget.id);
  }

  @override
  void dispose() {
    _cursor.dispose();
    super.dispose();
  }

  Future<void> _share() async {
    try {
      await context.services.sessions.shareGpx(widget.id);
    } on Exception {
      if (mounted) showMessage(context, S.shareFailed);
    }
  }

  Future<void> _rename(String name) => showSkiSheet<void>(
    context,
    (_) => _RenameSheet(
      name: name,
      onSave: (name) => context.services.sessions.rename(widget.id, name),
    ),
  );

  Future<void> _delete() async {
    final sure = await confirm(
      context,
      title: S.deleteTitle,
      text: S.deleteText,
      action: S.delete,
      keep: S.deleteKeep,
      dangerous: true,
    );
    if (!sure || !mounted) return;
    final navigator = Navigator.of(context);
    await context.services.sessions.delete(widget.id);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: context.services.sessions.sessions,
    builder: (context, all, _) {
      final summary = all.where((s) => s.id == widget.id).firstOrNull;
      final name = summary == null ? '' : dayTitle(summary);
      return Scaffold(
        appBar: AppBar(
          title: HeaderTitle(name, below: summary == null ? null : context.fmt.date(summary.start)),
          actions: [
            IconButton(
              tooltip: S.share,
              onPressed: _share,
              icon: const Icon(Icons.ios_share_rounded),
            ),
            PopupMenuButton<VoidCallback>(
              tooltip: S.more,
              onSelected: (action) => action(),
              itemBuilder: (_) => [
                PopupMenuItem(value: () => _rename(name), child: Text(S.rename)),
                PopupMenuItem(value: _delete, child: Text(S.delete)),
              ],
            ),
          ],
        ),
        body: FutureBuilder(
          future: _detail,
          builder: (context, loaded) => switch (loaded) {
            AsyncSnapshot(:final data?) => _content(context, data),
            AsyncSnapshot(connectionState: ConnectionState.done) => Center(
              child: Text(S.sessionMissing),
            ),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      );
    },
  );

  Widget _content(BuildContext context, SessionDetail day) {
    if (_track == null) print('PROBE loaded ${day.points.length} ${day.segments.length}');
    final track = _track ??= DayTrack(day.points, day.segments);
    void open(int index) => openSegment(context, track, index);
    final hasRuns = day.segments.any((s) => s.kind == SegmentKind.run);
    final hasTrack = track.profile.length > 1;
    final details = ListView(
      children: [
        Section(child: Numbers(day: day)),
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

class _RenameSheet extends StatefulWidget {
  const _RenameSheet({required this.name, required this.onSave});

  final String name;
  final Future<void> Function(String name) onSave;

  @override
  State<_RenameSheet> createState() => _RenameSheetState();
}

class _RenameSheetState extends State<_RenameSheet> {
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isNotEmpty) await widget.onSave(name);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHeader(S.renameTitle),
      TextField(
        controller: _name,
        autofocus: true,
        maxLength: 80,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(counterText: ''),
        onSubmitted: (_) => _save(),
      ),
      const SizedBox(height: 18),
      BusyButton(label: S.save, onPressed: _save),
    ],
  );
}
