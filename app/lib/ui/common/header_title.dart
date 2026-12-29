import 'package:material_ui/material_ui.dart';

import '../theme/colors.dart';

/// The title in a header, with a smaller line below it.
class HeaderTitle extends StatelessWidget {
  const HeaderTitle(this.title, {super.key, this.below});

  final String title;
  final String? below;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      if (below case final below?)
        Text(
          below,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall!
              .copyWith(color: context.colors.onHeader.soft, height: 1.2),
        ),
    ],
  );
}
