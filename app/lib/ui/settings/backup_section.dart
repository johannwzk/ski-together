import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/busy_button.dart';
import '../common/section.dart';
import '../common/sheets.dart';
import '../history/import_sheet.dart';
import '../services.dart';
import '../strings.dart';

/// All days in one file, to keep and to bring back.
class BackupSection extends StatelessWidget {
  const BackupSection({super.key});

  Future<void> _save(BuildContext context, Future<bool> Function() save, String done) async {
    String? message;
    try {
      if (await save()) message = done;
    } catch (_) {
      message = S.backupFailed;
    }
    if (message != null && context.mounted) showMessage(context, message);
  }

  @override
  Widget build(BuildContext context) {
    final AppServices(:backup, :sessions) = context.services;
    final text = Theme.of(context).textTheme;
    return Section(
      title: S.backupTitle,
      child: ListenableBuilder(
        listenable: Listenable.merge([backup.lastSaved, sessions.sessions]),
        builder: (context, _) {
          final saved = backup.lastSaved.value;
          final any = sessions.sessions.value.isNotEmpty;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                saved == null ? S.backupNever : S.backupSaved(context.fmt.date(saved)),
                style: text.titleSmall,
              ),
              Text(S.backupText, style: text.bodySmall),
              const SizedBox(height: 14),
              BusyButton(
                label: S.backupSave,
                quiet: true,
                onPressed: any ? () => _save(context, backup.save, S.backupDone) : null,
              ),
              const SizedBox(height: 10),
              BusyButton(
                label: S.backupRestore,
                quiet: true,
                onPressed: () => importDays(context, sessions),
              ),
              const SizedBox(height: 10),
              BusyButton(
                label: S.gpxSaveAll,
                quiet: true,
                onPressed: any ? () => _save(context, backup.saveGpx, S.gpxSaved) : null,
              ),
            ],
          );
        },
      ),
    );
  }
}
