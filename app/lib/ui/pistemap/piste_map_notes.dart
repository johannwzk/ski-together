import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'picture_scene.dart';
import 'piste_map_sheet.dart';

/// Whose piste map it is, and what cannot be seen on it.
class PisteMapNotes extends StatelessWidget {
  const PisteMapNotes({super.key, required this.view, required this.scene});

  final PisteMapView view;
  final PictureScene scene;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = Theme.of(context).textTheme.labelSmall!;
    final names = {
      if (scene.scene.me != null && scene.me == null) S.you,
      for (final p in scene.missing) p.name,
      if (scene.scene.meet != null && scene.meet == null) S.meetPoint,
    };
    final note = view.picture?.panorama == null
        ? S.pisteMapNew
        : names.isEmpty
        ? null
        : S.pisteMapMissing(names.join(', '));
    final owner = view.here?.source?.owner;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (note != null)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(10)),
            child: Text(
              note,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: style.copyWith(color: c.ink),
            ),
          ),
        if (owner != null)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => PisteMapSheet.open(context),
            child: Container(
              color: c.surface,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              child: Text(S.pisteMapCredits(owner), style: style.copyWith(fontSize: 11)),
            ),
          ),
      ],
    );
  }
}
