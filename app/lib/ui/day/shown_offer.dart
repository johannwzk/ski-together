import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../settings/shown_page.dart';
import '../strings.dart';
import '../theme/colors.dart';

/// Below all the numbers of today, for whom they are too many.
class ShownOffer extends StatelessWidget {
  const ShownOffer({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
    child: TextButton(
      style: TextButton.styleFrom(foregroundColor: context.colors.soft),
      onPressed: () =>
          Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const ShownPage())),
      child: Text(
        context.settings.hidden.isEmpty ? S.shownOffer : S.chooseShown,
        textAlign: TextAlign.center,
      ),
    ),
  );
}
