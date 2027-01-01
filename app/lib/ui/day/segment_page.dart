import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/measure_text.dart';
import '../common/one_line.dart';
import '../common/section.dart';
import '../format.dart';
import '../history/day_track.dart';
import '../history/track_charts.dart';
import '../history/track_slider.dart';
import '../history/track_view.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'segment_list.dart';
import 'timeline_bar.dart';

Future<void> openSegment(BuildContext context, DayTrack day, int index) {
  if (day.profile.length < 2) return Future.value();
  return Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => SegmentPage(day: day, initial: index),
    ),
  );
}

/// One run, lift or break: on the map, piste by piste and in numbers. Arrows, a
/// swipe or a tap in the bars below lead to the others of the day.
class SegmentPage extends StatefulWidget {
  const SegmentPage({super.key, required this.day, required this.initial});

  final DayTrack day;
  final int initial;

  @override
  State<SegmentPage> createState() => _SegmentPageState();
}

class _SegmentPageState extends State<SegmentPage> {
  late int _index = widget.initial;
  late final _pages = PageController(initialPage: _index);
  late final _cursor = ValueNotifier(widget.day.startOf(_index));

  @override
  void dispose() {
    _pages.dispose();
    _cursor.dispose();
    super.dispose();
  }

  void _show(int index) => setState(() {
    _index = index;
    _cursor.value = widget.day.startOf(index);
  });

  void _go(int index) {
    if (!_pages.hasClients || index == _index) return;
    // Far ones directly, else every page between would be shown for a moment.
    (index - _index).abs() > 1
        ? _pages.jumpToPage(index)
        : _pages.animateToPage(
            index,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final day = widget.day;
    return ValueListenableBuilder(
      valueListenable: context.services.mapData.view,
      builder: (context, view, _) => Scaffold(
        appBar: AppBar(
          // All pistes of a long run: smaller, then on two lines.
          title: FittedBox(
            fit: BoxFit.scaleDown,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: Text(
                segmentTitle(day.segments, _index, view.map, here: day.here),
                maxLines: 2,
              ),
            ),
          ),
          actions: [
            IconButton(
              tooltip: S.earlier,
              onPressed: _index == 0 ? null : () => _go(_index - 1),
              icon: const Icon(Icons.chevron_left_rounded, size: 34),
            ),
            IconButton(
              tooltip: S.laterOn,
              onPressed: _index == day.segments.length - 1 ? null : () => _go(_index + 1),
              icon: const Icon(Icons.chevron_right_rounded, size: 34),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: TrackView(
          day: day,
          cursor: _cursor,
          shown: _index,
          child: PageView.builder(
            controller: _pages,
            onPageChanged: _show,
            itemCount: day.segments.length,
            itemBuilder: (_, i) => _Details(day: day, index: i, cursor: _cursor, map: view.map),
          ),
        ),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: c.surface,
            border: Border(top: BorderSide(color: c.line)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
          child: SafeArea(
            top: false,
            child: TimelineBar(segments: day.segments, selected: _index, onTap: _go, legend: false),
          ),
        ),
      ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.day, required this.index, required this.cursor, required this.map});

  final DayTrack day;
  final int index;
  final ValueNotifier<double> cursor;
  final SkiMap map;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final s = day.segments[index];
    final parts = day.partsOf(index, map);
    return ListView(
      padding: const EdgeInsets.only(bottom: 12),
      children: [
        Section(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: switch (s.kind) {
              SegmentKind.run => [
                StatRow([
                  Stat(S.maxSpeed, fmt.speed(s.maxSpeed)),
                  Stat(S.length, fmt.distance(s.distanceM)),
                  Stat(S.vertical, fmt.ele(s.descentM)),
                ]),
                StatRow([
                  Stat(S.avgSpeed, fmt.speed(s.avgSpeed), size: 22),
                  Stat(S.time, fmt.exact(s.duration), size: 22),
                  Stat(S.steepest, fmt.slope(s.maxSlopeDeg), size: 22),
                ]),
              ],
              SegmentKind.lift => [
                StatRow([
                  Stat(S.time, fmt.exact(s.duration)),
                  Stat(S.vertical, fmt.ele(s.isRideDown ? s.descentM : s.ascentM)),
                  Stat(S.length, fmt.distance(s.distanceM)),
                ]),
              ],
              SegmentKind.rest => [
                StatRow([
                  Stat(S.time, fmt.duration(s.duration)),
                  Stat(S.altitude, fmt.ele(s.startEle)),
                ]),
              ],
            },
          ),
        ),
        if (parts.length > 1)
          Section(
            title: S.runParts,
            padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
            child: Column(
              children: [
                for (final p in parts)
                  _PartTile(
                    part: p,
                    map: map,
                    onTap: () => cursor.value = day.profile.secondsAt(p.start).clamp(0, day.end),
                  ),
              ],
            ),
          ),
        if (s.kind != SegmentKind.rest)
          Section(
            child: TrackCharts(day: day, cursor: cursor, shown: index),
          ),
      ],
    );
  }
}

/// A piste of the run; a tap moves the slider to where it began.
class _PartTile extends StatelessWidget {
  const _PartTile({required this.part, required this.map, required this.onTap});

  final Segment part;
  final SkiMap map;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final text = Theme.of(context).textTheme;
    final p = part;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Container(width: 6, color: partColor(context, p, map) ?? context.colors.rest),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(partTitle(p, map), style: text.titleSmall),
                    Text(
                      facts([
                        fmt.distance(p.distanceM),
                        S.downBy('${fmt.ele(p.descentM)}'),
                        fmt.exact(p.duration),
                      ]),
                      style: text.bodySmall,
                    ),
                    if (p.avgSlopeDeg != null && context.shows(ShownPart.steepness))
                      Text(
                        S.partSteepness(
                          '${fmt.slope(p.avgSlopeDeg)}',
                          '${fmt.slope(p.maxSlopeDeg)}',
                        ),
                        style: text.bodySmall,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              // Leaves room for whole words on the left, also with large text.
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 112),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    OneLine(S.upTo('${fmt.speed(p.maxSpeed)}'), style: text.titleMedium),
                    OneLine(S.onAverage('${fmt.speed(p.avgSpeed)}'), style: text.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
