import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/step_legend.dart';
import '../day/timeline_bar.dart';
import '../map/map_scene.dart';
import '../map/ski_map_view.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';
import 'day_track.dart';
import 'track_lines.dart';

/// The track of a day or of one run, coloured by speed or steepness, with a dot
/// at the chosen moment.
class SessionMap extends StatefulWidget {
  const SessionMap({
    super.key,
    required this.day,
    required this.cursor,
    required this.large,
    this.shown,
  });

  final DayTrack day;
  final ValueListenable<double> cursor;

  /// Whether the map fills the page.
  final ValueNotifier<bool> large;

  /// The run, lift or break to show; null for the whole day.
  final int? shown;

  @override
  State<SessionMap> createState() => _SessionMapState();
}

class _SessionMapState extends State<SessionMap> {
  static const _padding = EdgeInsets.fromLTRB(32, 76, 32, 56);

  final _map = SkiMapController();
  ColorSteps _steps = speedSteps;
  List<TrackLine> _track = const [];
  late List<GeoPoint> _places = _findPlaces();
  bool? _dark;

  @override
  void initState() {
    super.initState();
    widget.cursor.addListener(_follow);
    widget.large.addListener(_refit);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    context.services.mapData.ensureAround(widget.day.points.first.geo);
    if (_dark != context.isDark) _color();
  }

  @override
  void didUpdateWidget(SessionMap old) {
    super.didUpdateWidget(old);
    if (old.shown == widget.shown) return;
    _places = _findPlaces();
    _color();
    _refit();
  }

  @override
  void dispose() {
    widget.cursor.removeListener(_follow);
    widget.large.removeListener(_refit);
    super.dispose();
  }

  void _follow() => _map.keepInView(widget.day.profile.at(widget.cursor.value).geo);

  /// Once the map has its new size.
  void _refit() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _map.fit(_places, padding: _padding);
  });

  List<GeoPoint> _findPlaces() {
    final points = widget.day.points;
    final shown = widget.shown == null ? null : widget.day.segments[widget.shown!];
    final last = points.length - 1;
    final from = shown?.startIndex.clamp(0, last) ?? 0, to = shown?.endIndex.clamp(0, last) ?? last;
    return [for (var i = from; i < to; i += shown == null ? 10 : 1) points[i].geo, points[to].geo];
  }

  void _color() {
    _dark = context.isDark;
    final shown = widget.shown;
    if (shown == null || widget.day.segments[shown].kind == SegmentKind.run) {
      _track = dayTrack(widget.day, _steps, dark: _dark!, only: shown);
    } else {
      final color = segmentColor(context, widget.day.segments[shown].kind);
      _track = [TrackLine(_places, color, casing: context.colors.ink)];
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shown = widget.shown;
    final hasRuns = shown == null || widget.day.segments[shown].kind == SegmentKind.run;
    final small = Theme.of(context).textTheme.labelMedium!;
    return Stack(
      children: [
        Positioned.fill(
          child: ListenableBuilder(
            listenable: Listenable.merge([widget.cursor, context.services.mapData.view]),
            builder: (context, _) => SkiMapView(
              controller: _map,
              initialFit: _places,
              padding: _padding,
              faded: true,
              scene: MapScene(
                skiMap: context.services.mapData.view.value.map,
                track: _track,
                me: widget.day.profile.at(widget.cursor.value).geo,
                meColor: context.settings.color,
              ),
            ),
          ),
        ),
        if (hasRuns)
          Positioned(
            left: 12,
            top: 12,
            child: Material(
              color: c.surface,
              borderRadius: BorderRadius.circular(12),
              child: SegmentedButton<ColorSteps>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: speedSteps, label: Text(S.colorBySpeed)),
                  ButtonSegment(value: steepnessSteps, label: Text(S.colorBySteepness)),
                ],
                selected: {_steps},
                onSelectionChanged: (s) => setState(() {
                  _steps = s.first;
                  _color();
                }),
              ),
            ),
          ),
        Positioned(
          right: 12,
          top: 12,
          child: ValueListenableBuilder(
            valueListenable: widget.large,
            builder: (context, large, _) => IconButton(
              style: IconButton.styleFrom(
                backgroundColor: c.surface,
                foregroundColor: c.ink,
                fixedSize: const Size.square(48),
              ),
              tooltip: large ? S.smallerMap : S.largerMap,
              onPressed: () => widget.large.value = !large,
              icon: Icon(large ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (hasRuns)
                  Container(
                    width: 208,
                    color: c.surface,
                    padding: const EdgeInsets.fromLTRB(20, 8, 10, 2),
                    child: StepLegend(_steps),
                  ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 6, 3),
                    child: Text(
                      S.attribution,
                      textAlign: TextAlign.end,
                      style: small.copyWith(fontSize: 10),
                      maxLines: 2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
