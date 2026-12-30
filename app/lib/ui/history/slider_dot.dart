import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../map/map_camera.dart';

/// The dot of a slider, drawn above the map and looking like the map's own.
///
/// The map shows a new place late, on a still map up to half a second; this one
/// is drawn together with the slider.
class SliderDot extends StatelessWidget {
  const SliderDot({super.key, required this.at, required this.color, required this.camera});

  final GeoPoint at;
  final Color color;

  /// Null before there is a map.
  final MapCamera? camera;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: LayoutBuilder(
      builder: (context, box) => Stack(
        children: [
          if (camera case final camera?)
            Positioned.fromRect(
              rect: Rect.fromCircle(center: camera.project(at, box.biggest), radius: 13),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 4),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
