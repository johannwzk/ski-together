import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/sheets.dart';
import '../strings.dart';

/// Lets the person choose files and shows how the import goes. When they close the sheet before
/// it is done, it goes on and says so at the end.
Future<void> importDays(BuildContext context, SessionStore sessions) async {
  final GpxImport? import;
  try {
    import = await sessions.importGpx();
  } on Exception {
    if (context.mounted) showMessage(context, S.importFailed);
    return;
  }
  if (import == null || !context.mounted) return;
  ImportResult? seen;
  await showSkiSheet<void>(
    context,
    (_) => _ImportSheet(import: import!, onSeen: (result) => seen = result),
  );
  if (seen != null) return;
  String text;
  try {
    text = _summary(await import.result);
  } catch (_) {
    text = S.importFailed;
  }
  if (context.mounted) showMessage(context, text);
}

String _summary(ImportResult r) =>
    r.tooNew && r.imported + r.extended == 0 ? S.backupTooNew : S.importDone(r);

class _ImportSheet extends StatelessWidget {
  const _ImportSheet({required this.import, required this.onSeen});

  final GpxImport import;
  final ValueChanged<ImportResult> onSeen;

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: import.result,
    builder: (context, snapshot) {
      final result = snapshot.hasError ? const ImportResult() : snapshot.data;
      if (result == null) return _Reading(import.progress);
      onSeen(result);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: SheetHeader(
              snapshot.hasError ? S.importFailed : _summary(result),
              text: result.failed.isEmpty ? null : S.importUnreadable(result.failed),
            ),
          ),
          FilledButton(onPressed: () => Navigator.pop(context), child: Text(S.done)),
          if (result.imported + result.extended > 0) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: () async {
                Navigator.pop(context);
                await import.undo();
              },
              child: Text(S.undoImport),
            ),
          ],
        ],
      );
    },
  );
}

class _Reading extends StatelessWidget {
  const _Reading(this.progress);

  final ValueListenable<ImportProgress?> progress;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: progress,
    builder: (context, now, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(S.importReading),
        LinearProgressIndicator(
          // One file has no steps to show.
          value: now == null || now.total < 2 ? null : now.done / now.total,
          minHeight: 8,
          borderRadius: BorderRadius.circular(4),
        ),
        const SizedBox(height: 12),
        Text(
          now == null || now.total < 2 ? '' : S.importProgress(now.done, now.total),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    ),
  );
}
