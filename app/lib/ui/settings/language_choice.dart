import 'package:material_ui/material_ui.dart';

import '../common/sheets.dart';
import '../language.dart';
import '../services.dart';
import '../strings.dart';

/// Shows the language in use. The icon helps those who cannot read it.
class LanguageTile extends StatelessWidget {
  const LanguageTile({super.key});

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(S.language),
    subtitle: Text(Language.ofCode(context.settings.language)?.ownName ?? S.languageOfPhone),
    trailing: const Icon(Icons.translate_rounded),
    onTap: () => showSkiSheet<void>(context, (_) => const LanguageSheet()),
  );
}

class LanguageSheet extends StatelessWidget {
  const LanguageSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final store = context.services.settings;
    final chosen = Language.ofCode(context.settings.language);
    Widget option(Language? l, String title, [String? text]) => ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: text == null ? null : Text(text),
      selected: l == chosen,
      trailing: l == chosen ? const Icon(Icons.check_rounded) : null,
      onTap: () {
        store.update(store.settings.value.copyWith(language: l?.name ?? ''));
        Navigator.pop(context);
      },
    );
    // Android puts a chosen language in front of the phone's own.
    final phone = chosen == null ? language.ownName : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(S.language),
        option(null, S.languageOfPhone, phone),
        for (final l in Language.values) option(l, l.ownName),
      ],
    );
  }
}
