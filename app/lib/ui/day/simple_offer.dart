import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';

/// Below all the numbers of today, for whom they are too many.
class SimpleOffer extends StatelessWidget {
  const SimpleOffer({super.key});

  Future<void> _switch(BuildContext context) async {
    final store = context.services.settings;
    final messenger = ScaffoldMessenger.of(context);
    await store.update(store.settings.value.copyWith(simple: true));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(S.simpleOn),
          duration: const Duration(seconds: 8),
          persist: false,
          action: SnackBarAction(
            label: S.undo,
            onPressed: () => store.update(store.settings.value.copyWith(simple: false)),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
    child: TextButton(
      style: TextButton.styleFrom(foregroundColor: context.colors.soft),
      onPressed: () => _switch(context),
      child: Text(S.simpleOffer, textAlign: TextAlign.center),
    ),
  );
}
