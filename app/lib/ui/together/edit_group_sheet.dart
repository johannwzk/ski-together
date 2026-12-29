import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../common/busy_button.dart';
import '../common/labeled.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';

/// Longest time a server keeps a group.
const _longest = Duration(days: 14);

/// Name and last night of the group, for admins.
class EditGroupSheet extends StatefulWidget {
  const EditGroupSheet({super.key, required this.group});

  final GroupState group;

  @override
  State<EditGroupSheet> createState() => _EditGroupSheetState();
}

class _EditGroupSheetState extends State<EditGroupSheet> {
  late final _name = TextEditingController(text: widget.group.name);
  late DateTime _end = widget.group.expiresAt.toLocal();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// The end moved by whole days, or null when no group can end then.
  DateTime? _moved(int days) {
    final t = DateTime(_end.year, _end.month, _end.day + days, _end.hour, _end.minute);
    final now = uiNow();
    return t.isAfter(now) && t.isBefore(now.add(_longest)) ? t : null;
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final old = widget.group;
    try {
      await context.services.group.updateGroup(
        name: name.isEmpty || name == old.name ? null : name,
        expiresAt: _end.isAtSameMomentAs(old.expiresAt) ? null : _end,
      );
      if (mounted) Navigator.pop(context);
    } on GroupException catch (e) {
      if (mounted) setState(() => _error = S.groupError(e.code));
    }
  }

  @override
  Widget build(BuildContext context) {
    final (earlier, later) = (_moved(-1), _moved(1));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SheetHeader(S.editGroup),
        Labeled(
          S.groupName,
          child: TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            maxLength: 40,
            decoration: const InputDecoration(counterText: ''),
          ),
        ),
        const SizedBox(height: 18),
        Labeled(
          S.lastsUntil,
          child: Row(
            children: [
              IconButton.outlined(
                tooltip: S.dayEarlier,
                onPressed: earlier == null ? null : () => setState(() => _end = earlier),
                icon: const Icon(Icons.remove_rounded),
              ),
              Expanded(
                child: Text(
                  S.groupEnds(context.fmt.lastNight(_end)),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton.outlined(
                tooltip: S.dayLater,
                onPressed: later == null ? null : () => setState(() => _end = later),
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        ErrorNote(_error),
        BusyButton(label: S.save, onPressed: _save),
      ],
    );
  }
}
