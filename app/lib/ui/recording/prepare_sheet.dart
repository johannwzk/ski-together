import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/busy_button.dart';
import '../common/sheets.dart';
import '../settings/hardest_piste.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'issues.dart';

/// Asks for everything while there is time for it, right after the group was
/// chosen, and not with gloves at the lift.
Future<void> offerPrepare(BuildContext context, RecordingIssues issues) async {
  await askHardestPiste(context);
  await issues.check();
  if (!context.mounted || issues.urgent.isEmpty) return;
  await showSkiSheet<void>(
    context,
    (_) => PrepareSheet(issues: issues, title: S.prepareTitle, text: S.prepareText),
  );
}

/// All that is missing in one list, allowed one after the other with one button.
/// Can be skipped: Start asks again for what it cannot do without.
class PrepareSheet extends StatefulWidget {
  const PrepareSheet({super.key, required this.issues, required this.title, required this.text});

  final RecordingIssues issues;
  final String title;
  final String text;

  @override
  State<PrepareSheet> createState() => _PrepareSheetState();
}

class _PrepareSheetState extends State<PrepareSheet> {
  /// What was missing at any time. Allowed ones stay in the list with a tick.
  final _steps = <RecordingIssue>{};
  final _asked = <RecordingIssue>{};

  Future<void> _allow() async {
    final issues = widget.issues;
    while (true) {
      final next = issues.all.where((i) => !_asked.contains(i)).firstOrNull;
      if (next == null) break;
      _asked.add(next);
      await issues.fix(next);
      if (!mounted) return;
    }
    // Who says no to Android's question has decided.
    if (issues.all.isNotEmpty) await issues.refuse();
    if (mounted) Navigator.pop(context);
  }

  void _later() {
    widget.issues.refuse();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.issues,
    builder: (context, _) {
      final allows = widget.issues.allows;
      _steps.addAll(RecordingIssue.values.where((i) => !allows(i)));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(widget.title, text: widget.text),
          for (final step in RecordingIssue.values)
            if (_steps.contains(step)) _Step(text: S.prepareSteps[step]!, done: allows(step)),
          const SizedBox(height: 8),
          if (widget.issues.all.isEmpty)
            FilledButton(onPressed: () => Navigator.pop(context), child: Text(S.done))
          else ...[
            BusyButton(label: S.allow, onPressed: _allow),
            const SizedBox(height: 4),
            TextButton(onPressed: _later, child: Text(S.later)),
          ],
        ],
      );
    },
  );
}

/// A point of a list and not a box to tick, because nothing happens on a tap. The
/// point turns into a tick once the phone allows it.
class _Step extends StatelessWidget {
  const _Step({required this.text, required this.done});

  final String text;
  final bool done;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox.square(
          dimension: 24,
          child: done
              ? Icon(Icons.check_rounded, size: 24, color: context.colors.ink)
              : Icon(Icons.circle, size: 8, color: context.colors.soft),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyLarge)),
      ],
    ),
  );
}
