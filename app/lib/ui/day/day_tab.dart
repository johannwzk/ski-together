import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/bottom_bar.dart';
import '../common/header_title.dart';
import '../common/hideable.dart';
import '../common/section.dart';
import '../help/help_band.dart';
import '../history/day_track.dart';
import '../recording/issues.dart';
import '../recording/record_controls.dart';
import '../recording/recording_notes.dart';
import '../services.dart';
import '../settings/settings_page.dart';
import '../strings.dart';
import 'dashboard.dart';
import 'idle_day.dart';
import 'segment_list.dart';
import 'segment_page.dart';
import 'shown_offer.dart';
import 'simple_numbers.dart';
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
            actions: const [HelpButton(), SettingsButton()],
          ),
          body: Column(
            children: [
              if (live.status == RecorderStatus.paused) PausedBand(live: live),
              const HelpBand(),
              RecordingNotes(issues: issues, live: live),
              Expanded(
                child: idle
                    ? const IdleDay()
                    : context.simple
                    ? LayoutBuilder(
                        builder: (context, box) => ListView(
                          padding: const EdgeInsets.only(bottom: 12),
                          children: [
                            SimpleNumbers(stats: live.stats, room: box.maxHeight),
                            // Otherwise there would be nothing at all.
                            if (!context.shows(ShownPart.speed) &&
                                !context.shows(ShownPart.distance))
                              const ShownOffer(),
                          ],
                        ),
                      )
                    : ListView(
                        children: [
                          Dashboard(live: live),
                          if (context.shows(ShownPart.timeline))
                            Hideable(ShownPart.timeline, child: _Timeline(live: live)),
                          const ShownOffer(),
                        ],
                      ),
              ),
            ],
          ),
          bottomNavigationBar: BottomBar(child: RecordControls(issues: issues)),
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
      final heights = context.services.mapData.view.value.map.heights;
      final day = DayTrack(points, segments, heights: heights, here: live.last?.geo);
      await openSegment(context, day, index);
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
