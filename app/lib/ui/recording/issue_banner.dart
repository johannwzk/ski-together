import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/sheets.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'issues.dart';
import 'prepare_sheet.dart';

/// What the phone does not allow yet, with the button that puts it right. Several
/// things share one banner, which opens the list. Turned down, one line remains.
class IssueBanner extends StatelessWidget {
  const IssueBanner({super.key, required this.issues, required this.live});

  final RecordingIssues issues;
  final LiveSnapshot live;

  Future<void> _fix(BuildContext context) => issues.all.length == 1
      ? issues.fix(issues.all.single)
      : showSkiSheet<void>(
          context,
          (_) => PrepareSheet(issues: issues, title: S.keepTitle, text: S.keepText),
        );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: issues,
    builder: (context, _) {
      if (issues.all.isEmpty) return const SizedBox.shrink();
      final urgent = issues.urgent;
      final issue = urgent.firstOrNull ?? issues.all.first;
      final title = issues.all.length == 1 ? S.issueTitles[issue]! : S.notAllAllowed;
      return urgent.isEmpty
          ? _Line(title: title, onTap: () => _fix(context))
          : _Large(
              title: title,
              text: S.issueTexts[issue]!,
              onFix: () => _fix(context),
              onLater: issues.canWait ? issues.refuse : null,
            );
    },
  );
}

class _Large extends StatelessWidget {
  const _Large({
    required this.title,
    required this.text,
    required this.onFix,
    required this.onLater,
  });

  final String title;
  final String text;
  final VoidCallback onFix;
  final VoidCallback? onLater;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = Theme.of(context).textTheme;
    return Material(
      color: c.warnFill,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: style.titleSmall!.copyWith(color: c.warnInk)),
                    const SizedBox(height: 2),
                    Text(text, style: style.bodySmall!.copyWith(color: c.warnInk)),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Column(
              children: [
                FilledButton(
                  onPressed: onFix,
                  style: FilledButton.styleFrom(
                    backgroundColor: c.warnInk,
                    foregroundColor: c.warnFill,
                    minimumSize: const Size(72, 52),
                  ),
                  child: Text(S.fix),
                ),
                if (onLater != null)
                  TextButton(
                    onPressed: onLater,
                    style: TextButton.styleFrom(foregroundColor: c.warnInk),
                    child: Text(S.later),
                  )
                else
                  const SizedBox(height: 8),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Calm, but there as long as something is missing.
class _Line extends StatelessWidget {
  const _Line({required this.title, required this.onTap});

  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      container: true,
      button: true,
      child: Material(
        color: c.sunken,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 13, 12, 13),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 22, color: c.soft),
                const SizedBox(width: 12),
                Expanded(child: Text(title, style: Theme.of(context).textTheme.titleSmall)),
                Icon(Icons.chevron_right_rounded, color: c.soft),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
