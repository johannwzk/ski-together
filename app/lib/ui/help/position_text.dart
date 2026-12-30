import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';

/// A place as the rescue service asks for it, large enough to read out with
/// cold fingers.
class PositionText extends StatelessWidget {
  const PositionText(this.at, {super.key, this.ele, this.accuracy, this.warning});

  final GeoPoint at;
  final double? ele;
  final double? accuracy;

  /// Why the place may be wrong by now.
  final String? warning;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final fmt = context.fmt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final line in [
          at.lat < 0 ? S.south(fmt.degrees(-at.lat)) : S.north(fmt.degrees(at.lat)),
          at.lon < 0 ? S.west(fmt.degrees(-at.lon)) : S.east(fmt.degrees(at.lon)),
        ])
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(line, style: text.headlineMedium),
          ),
        const SizedBox(height: 6),
        if (ele != null) Text(S.helpHeight('${fmt.ele(ele)}'), style: text.bodyLarge),
        if (accuracy != null)
          Text(S.helpAccuracy('${fmt.distance(accuracy)}'), style: text.bodyLarge),
        if (warning != null)
          Text(warning!, style: text.bodyLarge!.copyWith(color: context.colors.danger)),
      ],
    );
  }
}
