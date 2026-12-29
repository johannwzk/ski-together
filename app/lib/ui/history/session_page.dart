import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/busy_button.dart';
import '../common/section.dart';
import '../common/sheets.dart';
import '../day/segment_list.dart';
import '../day/segment_page.dart';
import '../day/time_split.dart';
import '../day/timeline_bar.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'fast_ride.dart';
import 'numbers.dart';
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _detail ??= context.services.sessions.load(widget.id);
  }

  @override
  void dispose() {
    _marked.dispose();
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
      final name = summary?.name ?? '';
      return Scaffold(
        appBar: AppBar(
          backgroundColor: context.colors.surface,
          toolbarHeight: 72,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name),
              if (summary != null)
                Text(
                  '${context.fmt.date(summary.start)}, '
                  '${context.fmt.time(summary.start)}–${context.fmt.time(summary.end)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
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
                PopupMenuItem(value: () => _rename(name), child: const Text(S.rename)),
                PopupMenuItem(value: _delete, child: const Text(S.delete)),
              ],
            ),
          ],
        ),
        body: FutureBuilder(
          future: _detail,
          builder: (context, loaded) => switch (loaded) {
            AsyncSnapshot(:final data?) => _content(context, data),
            AsyncSnapshot(connectionState: ConnectionState.done) => const Center(
              child: Text(S.sessionMissing),
            ),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      );
    },
  );

  Widget _content(BuildContext context, SessionDetail day) {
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
      const SheetHeader(S.renameTitle),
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
