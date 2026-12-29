import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/busy_button.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'issues.dart';

/// Start does everything: asks for what is missing, records, and on the very
/// first day offers to keep Android from stopping it.
Future<void> startRecording(BuildContext context, RecordingIssues issues) async {
  final services = context.services;
  await issues.check();
  for (final issue in issues.missing) {
    if (!context.mounted) return;
    final go = await showSkiSheet<bool>(context, (_) => _AskSheet(issue: issue));
    if (go != true) return;
    await issues.fix(issue);
    // Turned down, or still open in the phone's settings.
    if (issues.all.contains(issue)) return;
  }
  try {
    await services.recorder.start();
  } on RecorderException catch (e) {
    await issues.check();
    if (context.mounted) showMessage(context, S.issueTexts[e.issue]!);
    return;
  }
  final firstDay = services.sessions.sessions.value.isEmpty;
  if (firstDay && issues.recommended.isNotEmpty && context.mounted) {
    await showSkiSheet<void>(context, (_) => KeepRecordingSheet(issues: issues));
  }
}

/// One sentence before the system asks its own question.
class _AskSheet extends StatelessWidget {
  const _AskSheet({required this.issue});

  final RecordingIssue issue;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHeader(S.askTitles[issue]!, text: S.askTexts[issue]),
      FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text(S.continueOn)),
    ],
  );
}

/// What keeps a recording alive in a pocket all day. Can be skipped.
class KeepRecordingSheet extends StatelessWidget {
  const KeepRecordingSheet({super.key, required this.issues});

  final RecordingIssues issues;

  Future<void> _allow(BuildContext context) async {
    for (final issue in issues.recommended) {
      await issues.fix(issue);
    }
    if (context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: issues,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetHeader(S.keepTitle, text: S.keepText),
        for (final issue in issues.recommended)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.arrow_forward_rounded, size: 22, color: context.colors.soft),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(S.keepSteps[issue]!, style: Theme.of(context).textTheme.bodyLarge),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        BusyButton(label: S.allow, onPressed: () => _allow(context)),
        const SizedBox(height: 4),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text(S.notNow)),
      ],
    ),
  );
}
