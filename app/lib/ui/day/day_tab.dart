import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../common/section.dart';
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

  @override
  Widget build(BuildContext context) {
    final recorder = context.services.recorder;
    return ValueListenableBuilder(
      valueListenable: recorder.live,
      builder: (context, live, _) {
        final idle = live.status == RecorderStatus.idle;
        return Scaffold(
          appBar: AppBar(
            title: _Title(live: live),
            toolbarHeight: 72,
            titleSpacing: 20,
            backgroundColor: context.colors.surface,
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
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: RecordControls(issues: issues),
          ),
        );
      },
    );
  }
}

class _Title extends StatelessWidget {
  const _Title({required this.live});

  final LiveSnapshot live;

  @override
  Widget build(BuildContext context) {
    final started = live.startedAt;
    final small = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(S.tabDay),
        if (live.status == RecorderStatus.recording && started != null)
          Text(live.gpsOk ? S.recordingSince(context.fmt.time(started)) : S.noGps, style: small),
      ],
    );
  }
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.live});

  final LiveSnapshot live;

  @override
  Widget build(BuildContext context) {
    final segments = live.segments;
    return Section(
      title: S.dayTimeline,
      padding: const EdgeInsets.fromLTRB(0, 18, 0, 8),
      child: segments.isEmpty
          ? const Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 16), child: Text(S.dayEmpty))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: TimelineBar(segments: segments),
                ),
                SegmentList(
                  segments: segments,
                  onTap: (index) async {
                    final points = await context.services.recorder.currentTrack();
                    if (!context.mounted) return;
                    await openSegment(context, segments: segments, points: points, index: index);
                  },
                ),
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
                  child: const Text(S.showDay),
                ),
              ),
            ],
          );
        }
        return Padding(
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
        );
      },
    );
  }
}
