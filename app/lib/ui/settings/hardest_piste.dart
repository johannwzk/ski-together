import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../together/layers_sheet.dart';
import 'choice.dart';

Future<void> _keep(SettingsStore store, [Difficulty? hardest]) =>
    store.update(store.settings.value.copyWith(maxDifficulty: hardest, pisteAsked: true));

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
      await _keep(context.services.settings, d);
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
      SheetHeader(S.hardestPiste, text: S.hardestPisteText),
      HardestPiste(
        onChosen: () {
          if (context.mounted) Navigator.pop(context);
        },
      ),
    ],
  );
}

/// Asks once what somebody likes to ski, before it matters: after the first start,
/// or, for who had the app before there was the question, at the first search.
/// Never on the slopes.
Future<void> askHardestPiste(BuildContext context) async {
  final services = context.services;
  if (services.settings.settings.value.pisteAsked) return;
  if (services.recorder.live.value.status != RecorderStatus.idle) return;
  final chosen = await showSkiSheet<Difficulty>(context, (_) => const _HardestQuestion());
  await _keep(services.settings, chosen);
}

/// Large answers; a tap on one is enough.
class _HardestQuestion extends StatelessWidget {
  const _HardestQuestion();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHeader(S.askHardest, text: S.askHardestText),
      for (final hardest in S.difficultyColors.keys)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: context.colors.sunken,
            borderRadius: BorderRadius.circular(18),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => Navigator.pop(context, hardest),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                child: Row(
                  children: [
                    DifficultyMark(hardest, size: 28),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Text(
                        S.upToPiste(hardest),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
