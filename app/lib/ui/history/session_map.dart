import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/scale_legend.dart';
import '../day/timeline_bar.dart';
import '../map/map_camera.dart';
import '../map/map_scene.dart';
import '../map/ski_map_view.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';
import 'day_track.dart';
import 'fast_stretch.dart';
import 'replay.dart';
import 'slider_dot.dart';
import 'stretch_card.dart';
import 'track_lines.dart';

/// The track of a day or of one run, coloured by speed or steepness, with a dot
/// at the chosen moment.
class SessionMap extends StatefulWidget {
  const SessionMap({
    super.key,
    required this.day,
    required this.cursor,
    required this.large,
    required this.replay,
    this.shown,
    this.stretch,
  });

  final DayTrack day;
  final ValueListenable<double> cursor;

  /// Whether the map fills the page.
  final ValueNotifier<bool> large;
  final Replay replay;

  /// The run, lift or break to show; null for the whole day.
  final int? shown;

  /// The stretch of the day that is shown instead of all of it.
  final ValueNotifier<FastStretch?>? stretch;

  @override
  State<SessionMap> createState() => _SessionMapState();
}

class _SessionMapState extends State<SessionMap> {
  static const _padding = EdgeInsets.fromLTRB(32, 76, 32, 66);

  final _map = SkiMapController();
  bool _wantsSpeed = true;
  List<TrackLine> _track = const [];
  late List<GeoPoint> _places = _findPlaces();
  ({bool dark, SteepnessColors steepness, bool speed, bool slope})? _look;

  bool get _speed => context.shows(ShownPart.speed);
  bool get _steepness => context.shows(ShownPart.steepness);

  /// By the only one of the two that is shown, or else by the chosen one.
  bool get _bySpeed => _speed && (_wantsSpeed || !_steepness);

  /// Nothing to colour the track by in the simple mode, and when both are hidden.
  bool get _colored => !context.simple && (_speed || _steepness);

  FastStretch? get _stretch => widget.stretch?.value;

  ColorScale get _scale =>
      _bySpeed || _stretch != null ? speedScale : steepnessScale(context.settings.steepness);

  @override
  void initState() {
    super.initState();
    widget.cursor.addListener(_follow);
    widget.large.addListener(_refit);
    widget.stretch?.addListener(_showStretch);
    if (_stretch != null) _refit();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    context.services.mapData.ensureAround(widget.day.points.first.geo);
    final look = (
      dark: context.isDark,
      steepness: context.settings.steepness,
      speed: _speed,
      slope: _steepness,
    );
    if (_look == look) return;
    _look = look;
    _color();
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
    widget.stretch?.removeListener(_showStretch);
    super.dispose();
  }

  GeoPoint get _here => widget.day.profile.at(widget.cursor.value).geo;

  void _showStretch() {
    setState(() {
      _places = _findPlaces();
      _color();
    });
    _refit();
  }

  void _follow() => _map.keepInView(_here);

  /// Once the map has its new size.
  void _refit() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    // 100 m are too short to be seen from as far away as a day.
    final maxZoom = _stretch == null ? MapCamera.fitZoom : 16.0;
    _map.fit(_places, padding: _padding, maxZoom: maxZoom);
  });

  List<GeoPoint> _findPlaces() {
    if (_stretch case final stretch?) {
      final track = widget.day.profile;
      return [
        track.at(stretch.from).geo,
        for (var i = track.indexAt(stretch.from) + 1; i <= track.indexAt(stretch.to); i++)
          track.geo(i),
        track.at(stretch.to).geo,
      ];
    }
    final points = widget.day.points;
    final shown = widget.shown == null ? null : widget.day.segments[widget.shown!];
    final last = points.length - 1;
    final from = shown?.startIndex.clamp(0, last) ?? 0, to = shown?.endIndex.clamp(0, last) ?? last;
    return [for (var i = from; i < to; i += shown == null ? 10 : 1) points[i].geo, points[to].geo];
  }

  void _color() {
    final shown = widget.shown;
    if (_stretch case final stretch?) {
      _track = stretchTrack(widget.day, from: stretch.from, to: stretch.to, dark: context.isDark);
    } else if (shown == null || widget.day.segments[shown].kind == SegmentKind.run) {
      final scale = _colored ? _scale : null;
      _track = dayTrack(widget.day, scale, dark: context.isDark, only: shown);
    } else {
      final color = segmentColor(context, widget.day.segments[shown].kind);
      _track = [TrackLine(_places, color, casing: context.colors.ink)];
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shown = widget.shown;
    final hasRuns =
        _colored && (shown == null || widget.day.segments[shown].kind == SegmentKind.run);
    final small = Theme.of(context).textTheme.labelMedium!;
    return Stack(
      children: [
        Positioned.fill(
          child: ListenableBuilder(
            listenable: context.services.mapData.view,
            builder: (context, _) => SkiMapView(
              controller: _map,
              initialFit: _places,
              padding: _padding,
              faded: true,
              scene: MapScene(skiMap: context.services.mapData.view.value.map, track: _track),
            ),
          ),
        ),
        Positioned.fill(
          child: ListenableBuilder(
            listenable: Listenable.merge([widget.cursor, _map.camera]),
            builder: (context, _) => SliderDot(
              at: _here,
              color: memberColor(context.settings.color),
              camera: _map.camera.value,
            ),
          ),
        ),
        if (_stretch case final stretch?)
          Positioned(
            left: 12,
            top: 12,
            right: 72,
            child: Align(
              alignment: Alignment.topLeft,
              child: StretchCard(
                day: widget.day,
                stretch: stretch,
                onClose: () => widget.stretch!.value = null,
              ),
            ),
          )
        else if (hasRuns && _speed && _steepness)
          Positioned(
            left: 12,
            top: 12,
            child: Material(
              color: c.surface,
              borderRadius: BorderRadius.circular(12),
              child: SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: true, label: Text(S.colorBySpeed)),
                  ButtonSegment(value: false, label: Text(S.colorBySteepness)),
                ],
                selected: {_bySpeed},
                onSelectionChanged: (s) => setState(() {
                  _wantsSpeed = s.first;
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
          right: 12,
          top: 68,
          child: ListenableBuilder(
            listenable: widget.replay,
            builder: (context, _) => widget.replay.playing
                ? _SpeedButton(speed: widget.replay.speed, onPressed: widget.replay.nextSpeed)
                : const SizedBox.shrink(),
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
                    child: ScaleLegend(_scale),
                  ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 6, 3),
                    child: Text(
                      S.attribution,
                      textAlign: TextAlign.end,
                      style: small.copyWith(fontSize: 10),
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

/// How fast the replay runs; a tap goes on to the next speed.
class _SpeedButton extends StatelessWidget {
  const _SpeedButton({required this.speed, required this.onPressed});

  final double speed;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: S.replaySpeed,
    child: TextButton(
      style: TextButton.styleFrom(
        backgroundColor: context.colors.surface,
        foregroundColor: context.colors.ink,
        fixedSize: const Size.square(48),
        padding: EdgeInsets.zero,
        shape: const CircleBorder(),
      ),
      onPressed: onPressed,
      child: Text(speed == 0.5 ? '½×' : '${speed.round()}×', maxLines: 1, softWrap: false),
    ),
  );
}
