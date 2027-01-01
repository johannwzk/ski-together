import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/measure_text.dart';
import '../day/segment_list.dart';
import '../day/timeline_bar.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';
import 'day_track.dart';
import 'replay.dart';
import 'scrub_area.dart';

/// What was at one moment, and the slider that chooses it. Always in the same
/// place, so no finger ever covers the numbers.
class TrackSlider extends StatelessWidget {
  const TrackSlider({
    super.key,
    required this.day,
    required this.cursor,
    required this.replay,
    this.shown,
    this.onOpen,
  });

  final DayTrack day;
  final ValueNotifier<double> cursor;
  final Replay replay;

  /// The run, lift or break the slider covers; null for the whole day.
  final int? shown;

  /// A tap on the name of what was at the moment.
  final void Function(int index)? onOpen;

  @override
  Widget build(BuildContext context) {
    final from = shown == null ? 0.0 : day.startOf(shown!);
    final to = shown == null ? day.end : day.endOf(shown!);
    final span = math.max(to - from, 1.0);
    double position() => ((cursor.value - from) / span).clamp(0.0, 1.0);
    void move(double part) => cursor.value = from + part * span;
    void step(double seconds) => cursor.value = (cursor.value + seconds).clamp(from, to);
    return ValueListenableBuilder(
      valueListenable: context.services.mapData.view,
      builder: (context, view, _) => Container(
        color: context.colors.surface,
        padding: const EdgeInsets.only(top: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!context.simple)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: ValueListenableBuilder(
                  valueListenable: cursor,
                  builder: (context, seconds, _) =>
                      _Readout(day: day, seconds: seconds, map: view.map, onOpen: onOpen),
                ),
              ),
            Row(
              children: [
                _PlayButton(replay),
                Expanded(
                  child: Semantics(
                    slider: true,
                    label: S.momentSlider,
                    onIncrease: () => step(span / 50),
                    onDecrease: () => step(-span / 50),
                    child: ScrubArea(
                      atOnce: true,
                      left: _SliderPainter.left,
                      right: _SliderPainter.right,
                      position: position,
                      onScrub: move,
                      child: SizedBox(
                        height: 48,
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _SliderPainter(
                              pieces: _pieces(context, view.map, from, span),
                              cursor: cursor,
                              position: position,
                              thumb: context.colors.ink,
                              ring: context.colors.surface,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (context.simple)
                  Padding(
                    padding: const EdgeInsets.only(right: 20),
                    child: ValueListenableBuilder(
                      valueListenable: cursor,
                      builder: (context, seconds, _) => Text(
                        context.fmt.time(day.profile.at(seconds).time),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// The day in runs, lifts and breaks, a run in its pistes; in the simple mode one line.
  List<_Piece> _pieces(BuildContext context, SkiMap map, double from, double span) {
    if (context.simple) return [_Piece(0, 1, context.colors.soft, 5)];
    double part(DateTime t) => ((day.profile.secondsAt(t) - from) / span).clamp(0.0, 1.0);
    if (shown == null) {
      return [
        for (final s in day.segments)
          _Piece(part(s.start), part(s.end), segmentColor(context, s.kind), switch (s.kind) {
            SegmentKind.run => 16,
            SegmentKind.lift => 9,
            SegmentKind.rest => 4,
          }),
      ];
    }
    return [
      for (final p in day.partsOf(shown!, map))
        _Piece(
          part(p.start),
          part(p.end),
          partColor(context, p, map) ?? segmentColor(context, p.kind),
          12,
        ),
    ];
  }
}

/// The colour of the piste of a part of a run.
Color? partColor(BuildContext context, Segment part, SkiMap map) {
  final piste = map.pisteById[part.featureId];
  return piste == null ? null : difficultyColor(piste.difficulty, dark: context.isDark);
}

class _Readout extends StatelessWidget {
  const _Readout({required this.day, required this.seconds, required this.map, this.onOpen});

  final DayTrack day;
  final double seconds;
  final SkiMap map;
  final void Function(int index)? onOpen;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final text = Theme.of(context).textTheme;
    final at = day.profile.at(seconds);
    final index = day.segmentAt(seconds);
    final isRun = index != null && day.segments[index].kind == SegmentKind.run;
    final title = index == null
        ? ''
        : isRun
        ? partTitle(day.partAt(seconds, map)!, map)
        : segmentTitle(day.segments, index, map, here: day.here);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onOpen == null || index == null ? null : () => onOpen!(index),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: text.titleSmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (onOpen != null && index != null)
                      Icon(Icons.chevron_right_rounded, size: 22, color: context.colors.soft),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(fmt.time(at.time), style: text.titleSmall),
            ],
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: MediaQuery.textScalerOf(context).scale(28),
          child: StatRow([
            if (context.shows(ShownPart.speed)) MeasureText(fmt.speed(at.speed), size: 28),
            if (context.shows(ShownPart.altitude)) MeasureText(fmt.ele(at.ele), size: 28),
            // On a lift it would be the steepness of the cable.
            if (context.shows(ShownPart.steepness))
              isRun ? MeasureText(fmt.slope(at.slopeDeg), size: 28) : const SizedBox.shrink(),
          ]),
        ),
      ],
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton(this.replay);

  final Replay replay;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: replay,
    builder: (context, _) => Padding(
      padding: const EdgeInsets.only(left: 10),
      child: IconButton(
        tooltip: replay.playing ? S.replayPause : S.replayStart,
        onPressed: replay.plan.isEmpty ? null : replay.toggle,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        icon: Icon(replay.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 34),
      ),
    ),
  );
}

class _Piece {
  const _Piece(this.from, this.to, this.color, this.height);

  /// 0 to 1.
  final double from, to;
  final Color color;
  final double height;
}

class _SliderPainter extends CustomPainter {
  _SliderPainter({
    required this.pieces,
    required this.cursor,
    required this.position,
    required this.thumb,
    required this.ring,
  }) : super(repaint: cursor);

  /// Keeps the thumb away from the edge, where a swipe means "back".
  static const left = 18.0, right = 32.0;

  final List<_Piece> pieces;
  final Listenable cursor;
  final double Function() position;
  final Color thumb;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width - left - right, y = size.height / 2;
    for (final p in pieces) {
      final x = left + p.from * width;
      canvas.drawRect(
        Rect.fromLTWH(x, y - p.height / 2, math.max(1, (p.to - p.from) * width - 1), p.height),
        Paint()..color = p.color,
      );
    }
    final at = Offset(left + position() * width, y);
    canvas
      ..drawCircle(at, 16, Paint()..color = ring)
      ..drawCircle(at, 13, Paint()..color = thumb)
      ..drawCircle(at, 5, Paint()..color = ring);
  }

  @override
  bool shouldRepaint(_SliderPainter old) => true;
}
