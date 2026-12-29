import 'package:material_ui/material_ui.dart';

import '../common/sheets.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'create_group_sheet.dart';
import 'join_group_sheet.dart';

/// What the panel offers to somebody who skis alone so far.
class NoGroupPanel extends StatelessWidget {
  const NoGroupPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(S.noGroupTitle, style: text.titleLarge),
          const SizedBox(height: 4),
          Text(S.noGroupText, style: text.bodyMedium!.copyWith(color: context.colors.soft)),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () => showSkiSheet<void>(context, (_) => const CreateGroupSheet()),
            child: const Text(S.createGroup),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () => showSkiSheet<void>(context, (_) => const JoinGroupSheet()),
            child: const Text(S.joinGroup),
          ),
        ],
      ),
    );
  }
}
