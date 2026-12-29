import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../common/header_title.dart';
import '../common/section.dart';
import '../history/day_track.dart';
import '../history/session_page.dart';
import '../recording/issues.dart';
import '../recording/record_controls.dart';
import '../recording/recording_notes.dart';
import '../services.dart';
import '../settings/settings_page.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'dashboard.dart';
import 'segment_list.dart';
import 'segment_page.dart';
import 'timeline_bar.dart';

/// The numbers of today, live.
class DayTab extends StatelessWidget {
  const DayTab({super.key, required this.issues});

  final RecordingIssues issues;

  static String? _state(BuildContext context, LiveSnapshot live) {
    final started = live.startedAt;
    if (live.status != RecorderStatus.recording || started == null) return null;
    return live.gpsOk ? S.recordingSince(context.fmt.time(started)) : S.noGps;
  }

  @override
  Widget build(BuildContext context) {
    final recorder = context.services.recorder;
    return ValueListenableBuilder(
      valueListenable: recorder.live,
      builder: (context, live, _) {
        final idle = live.status == RecorderStatus.idle;
        return Scaffold(
          appBar: AppBar(
            title: HeaderTitle(S.tabDay, below: _state(context, live)),
            actions: const [SettingsButton()],
          ),
          body: Column(
            children: [
              if (live.status == RecorderStatus.paused) PausedBand(live: live),
              RecordingNotes(issues: issues, live: live),
              Expanded(
                child: idle
                    ? const _Idle()
                    : ListView(
                        children: [
                          Dashboard(live: live),
                          _Timeline(live: live),
                        ],
                      ),
              ),
            ],
          ),
          bottomNavigationBar: Container(
            decoration: BoxDecoration(
              color: context.colors.surface,
              border: Border(top: BorderSide(color: context.colors.line)),
            ),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: RecordControls(issues: issues),
          ),
        );
      },
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.live});

  final LiveSnapshot live;

  @override
  Widget build(BuildContext context) {
    final segments = live.segments;
    Future<void> open(int index) async {
      final points = await context.services.recorder.currentTrack();
      if (!context.mounted || points.isEmpty) return;
      await openSegment(context, DayTrack(points, segments, here: live.last?.geo), index);
    }

    return Section(
      title: S.dayTimeline,
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 8),
      child: segments.isEmpty
          ? Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(S.dayEmpty))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                  child: TimelineBar(segments: segments, onTap: open),
                ),
                SegmentList(segments: segments, onTap: open, here: live.last?.geo),
              ],
            ),
    );
  }
}

/// Before the first lift, or after the day was ended.
class _Idle extends StatelessWidget {
  const _Idle();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ValueListenableBuilder(
      valueListenable: context.services.sessions.sessions,
      builder: (context, sessions, _) {
        final now = uiNow().toLocal();
        final today = sessions.where((s) {
          final d = s.start.toLocal();
          return d.year == now.year && d.month == now.month && d.day == now.day;
        }).firstOrNull;
        if (today != null) {
          return ListView(
            children: [
              Dashboard(
                live: LiveSnapshot(status: RecorderStatus.idle, stats: today.stats),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: OutlinedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(builder: (_) => SessionPage(id: today.id)),
                  ),
                  child: Text(S.showDay),
                ),
              ),
            ],
          );
        }
        // In the middle, and scrolls when a warning and large text leave little room.
        return LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: box.maxWidth, minHeight: box.maxHeight),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(S.dayIdleTitle, style: text.headlineMedium),
                    const SizedBox(height: 10),
                    Text(S.dayIdleText, style: text.bodyLarge),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
