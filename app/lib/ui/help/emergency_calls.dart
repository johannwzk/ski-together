import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../settings/about_page.dart';
import '../strings.dart';
import '../theme/colors.dart';

/// One button for each number that reaches the rescue service from a place. The one
/// that works everywhere is first and larger.
class EmergencyCalls extends StatelessWidget {
  const EmergencyCalls({super.key, required this.at});

  /// Null unless the place is known now: an old one may be in another country.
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
        padding: EdgeInsets.symmetric(vertical: first ? 22 : 12, horizontal: 18),
      ),
      onPressed: () =>
          openLink(context, 'tel:${number.number}', failed: S.callFailed(number.number)),
      child: Row(
        children: [
          Icon(Icons.call_rounded, size: first ? 38 : 28),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  S.call(number.number),
                  style: (first ? text.headlineMedium : text.titleLarge)!.copyWith(
                    color: c.surface,
                  ),
                ),
                Text(S.emergencyNumber(number), style: text.bodyMedium!.copyWith(color: c.surface)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
