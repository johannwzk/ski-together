import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/step_legend.dart';
import '../map/map_scene.dart';
import '../map/ski_map_view.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';
import 'track_lines.dart';

/// The track of a day, its runs coloured by speed or steepness.
class SessionMap extends StatefulWidget {
  const SessionMap({super.key, required this.day, required this.marked});

  final SessionDetail day;
  final ValueListenable<GeoPoint?> marked;

  @override
  State<SessionMap> createState() => _SessionMapState();
}

class _SessionMapState extends State<SessionMap> {
  ColorSteps _steps = speedSteps;
  List<TrackLine>? _track;
  bool? _dark;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    context.services.mapData.ensureAround(widget.day.points.first.geo);
    if (_dark != context.isDark) _color(_steps);
  }

  void _color(ColorSteps steps) {
    _dark = context.isDark;
    _steps = steps;
    _track = dayTrack(widget.day.points, widget.day.segments, steps, dark: _dark!);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final points = widget.day.points;
    return Column(
      children: [
        Expanded(
          child: ListenableBuilder(
            listenable: Listenable.merge([widget.marked, context.services.mapData.view]),
            builder: (context, _) => SkiMapView(
              initialFit: [for (var i = 0; i < points.length; i += 10) points[i].geo],
              padding: const EdgeInsets.all(28),
              faded: true,
              scene: MapScene(
                skiMap: context.services.mapData.view.value.map,
                track: _track!,
                me: widget.marked.value,
                meColor: context.settings.color,
              ),
            ),
          ),
        ),
        Container(
          color: c.surface,
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
          child: Row(
            children: [
              SegmentedButton<ColorSteps>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: speedSteps, label: Text(S.colorBySpeed)),
                  ButtonSegment(value: steepnessSteps, label: Text(S.colorBySteepness)),
                ],
                selected: {_steps},
                onSelectionChanged: (s) => setState(() => _color(s.first)),
              ),
              const SizedBox(width: 14),
              Expanded(child: StepLegend(_steps)),
            ],
          ),
        ),
        Divider(height: 1, color: c.line),
      ],
    );
  }
}
