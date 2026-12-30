import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../settings/about_page.dart';
import '../strings.dart';
import '../theme/colors.dart';

/// One large button for each number that reaches the rescue service from a place,
/// the best one first.
class EmergencyCalls extends StatelessWidget {
  const EmergencyCalls({super.key, required this.at});

  final GeoPoint? at;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      for (final (i, number) in emergencyNumbers(at).indexed) _Call(number, first: i == 0),
    ],
  );
}

class _Call extends StatelessWidget {
  const _Call(this.number, {required this.first});

  final EmergencyNumber number;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fill = first ? c.danger : c.ink;
    final text = Theme.of(context).textTheme;
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: fill,
        foregroundColor: c.surface,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
      ),
      onPressed: () =>
          openLink(context, 'tel:${number.number}', failed: S.callFailed(number.number)),
      child: Row(
        children: [
          const Icon(Icons.call_rounded, size: 30),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(S.call(number.number), style: text.headlineSmall!.copyWith(color: c.surface)),
                Text(S.emergencyNumber(number), style: text.bodyMedium!.copyWith(color: c.surface)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
