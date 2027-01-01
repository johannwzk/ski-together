import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import 'friend_tile.dart';

/// Friends who stand so close together that the map cannot show them one by one.
class CrowdSheet extends StatelessWidget {
  const CrowdSheet({super.key, required this.ids, this.me, required this.onFollow});

  final List<String> ids;
  final GeoPoint? me;
  final ValueChanged<String> onFollow;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: context.services.group.view,
    builder: (context, view, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(S.whoIsHere),
        for (final m in view.others)
          if (ids.contains(m.id))
            FriendTile(
              member: m,
              from: me,
              inset: 0,
              onTap: () {
                Navigator.pop(context);
                onFollow(m.id);
              },
            ),
      ],
    ),
  );
}
