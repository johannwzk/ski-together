import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'issues.dart';
import 'prepare_sheet.dart';

/// One problem at a time, with the button that fixes it.
class IssueBanner extends StatelessWidget {
  const IssueBanner({super.key, required this.issues});

  final RecordingIssues issues;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: issues,
    builder: (context, _) {
      final issue = issues.shown;
      if (issue == null) return const SizedBox.shrink();
      final running = context.services.recorder.live.value.status != RecorderStatus.idle;
      if (running && !issues.missing.contains(issue)) return _QuietHint(issues: issues);
      final c = context.colors;
      final text = Theme.of(context).textTheme;
      return Material(
        color: c.warnFill,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(S.issueTitles[issue]!, style: text.titleSmall!.copyWith(color: c.warnInk)),
                    const SizedBox(height: 2),
                    Text(S.issueTexts[issue]!, style: text.bodySmall!.copyWith(color: c.warnInk)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                children: [
                  FilledButton(
                    onPressed: () => issues.fix(issue),
                    style: FilledButton.styleFrom(
                      backgroundColor: c.warnInk,
                      foregroundColor: c.warnFill,
                      minimumSize: const Size(72, 52),
                    ),
                    child: const Text(S.fix),
                  ),
                  if (issues.recommended.contains(issue))
                    TextButton(
                      onPressed: issues.postpone,
                      style: TextButton.styleFrom(foregroundColor: c.warnInk),
                      child: const Text(S.later),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// One calm line that stays as long as the recording is not safe in a pocket.
class _QuietHint extends StatelessWidget {
  const _QuietHint({required this.issues});

  final RecordingIssues issues;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = Theme.of(context).textTheme.titleSmall!;
    return Material(
      color: c.sunken,
      child: InkWell(
        onTap: () => showSkiSheet<void>(
          context,
          (_) => PrepareSheet(issues: issues, title: S.keepTitle, text: S.keepText),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 13, 12, 13),
          child: Row(
            children: [
              Icon(Icons.battery_alert_rounded, size: 22, color: c.soft),
              const SizedBox(width: 12),
              Expanded(child: Text(S.mayStop, style: style)),
              Icon(Icons.chevron_right_rounded, color: c.soft),
            ],
          ),
        ),
      ),
    );
  }
}
