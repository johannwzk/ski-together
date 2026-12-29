import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import 'issues.dart';
import 'prepare_sheet.dart';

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
  if (firstDay && !issues.postponed && issues.recommended.isNotEmpty && context.mounted) {
    await showSkiSheet<void>(
      context,
      (_) => PrepareSheet(issues: issues, title: S.keepTitle, text: S.keepText),
    );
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
