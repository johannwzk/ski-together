import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/busy_button.dart';
import '../common/sheets.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'issues.dart';

/// Asks for everything a recording needs while there is time for it, right
/// after the group was chosen, and not with gloves at the lift.
Future<void> offerPrepare(BuildContext context, RecordingIssues issues) async {
  await issues.check();
  if (!context.mounted || issues.postponed || issues.all.isEmpty) return;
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
  /// Done ones stay in the list with a tick.
  late final _steps = {
    ...widget.issues.missing,
    ...widget.issues.recommended,
    // Android can only be asked for this once the app has the location.
    if (widget.issues.missing.contains(RecordingIssue.locationPermission))
      RecordingIssue.backgroundLocation,
  };
  final _asked = <RecordingIssue>{};

  Future<void> _allow() async {
    final issues = widget.issues;
    while (true) {
      final next = [
        ...issues.missing,
        ...issues.recommended,
      ].where((i) => !_asked.contains(i)).firstOrNull;
      if (next == null) break;
      _asked.add(next);
      await issues.fix(next);
      if (!mounted) return;
    }
    if (mounted) Navigator.pop(context);
  }

  void _later() {
    widget.issues.postpone();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.issues,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(widget.title, text: widget.text),
        for (final step in RecordingIssue.values)
          if (_steps.contains(step))
            _Step(
              text: S.prepareSteps[step]!,
              done: _asked.contains(step) && !widget.issues.all.contains(step),
            ),
        const SizedBox(height: 8),
        BusyButton(label: S.allow, onPressed: _allow),
        const SizedBox(height: 4),
        TextButton(onPressed: _later, child: const Text(S.later)),
      ],
    ),
  );
}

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
        Icon(
          done ? Icons.check_circle_rounded : Icons.circle_outlined,
          size: 24,
          color: done ? context.colors.ink : context.colors.soft,
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyLarge)),
      ],
    ),
  );
}
