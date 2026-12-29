import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import '../together/layers_sheet.dart';
import 'choice.dart';

/// The hardest colour I ski, which the search for meeting places keeps to.
class HardestPiste extends StatelessWidget {
  const HardestPiste({super.key, this.onChosen});

  final VoidCallback? onChosen;

  @override
  Widget build(BuildContext context) => Choice<Difficulty>(
    value: context.settings.maxDifficulty,
    options: S.difficultyColors,
    icon: (d) => DifficultyMark(d),
    onChanged: (d) async {
      final store = context.services.settings;
      await store.update(store.settings.value.copyWith(maxDifficulty: d));
      onChosen?.call();
    },
  );
}

class HardestPisteSheet extends StatelessWidget {
  const HardestPisteSheet({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SheetHeader(S.hardestPiste, text: S.hardestPisteText),
      HardestPiste(
        onChosen: () {
          if (context.mounted) Navigator.pop(context);
        },
      ),
    ],
  );
}
