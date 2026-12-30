import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'help_page.dart';

/// Stays on both live tabs while my call for help is out, so that it is taken
/// back in the end.
class HelpBand extends StatelessWidget {
  const HelpBand({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: context.services.group.myHelp,
    builder: (context, help, _) {
      if (help == null || help.ended) return const SizedBox();
      final c = context.colors;
      final text = Theme.of(context).textTheme;
      final style = text.titleMedium!.copyWith(color: c.surface);
      final band = Material(
        color: c.danger,
        child: InkWell(
          onTap: () => openHelp(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(
              children: [
                Icon(Icons.sos_rounded, color: c.surface, size: 30),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(help.lost ? S.helpLost : S.youCalledForHelp, style: style),
                      if (help.sentAt == null && !help.lost)
                        Text(S.helpNotSent, style: text.bodyMedium!.copyWith(color: c.surface)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: c.surface),
              ],
            ),
          ),
        ),
      );
      // Otherwise a screen reader takes it for as large as the page.
      return Semantics(container: true, button: true, child: band);
    },
  );
}

/// Always in the same place, also for who skis alone.
class HelpButton extends StatelessWidget {
  const HelpButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: S.helpTitle,
    onPressed: () => openHelp(context),
    icon: const Icon(Icons.sos_rounded, size: 30),
  );
}
