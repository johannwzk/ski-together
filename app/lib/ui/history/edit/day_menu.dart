import 'package:material_ui/material_ui.dart';

import '../../../app_api.dart';
import '../../common/busy_button.dart';
import '../../common/menu_at.dart';
import '../../common/sheets.dart';
import '../../format.dart';
import '../../services.dart';
import '../../strings.dart';
import '../../theme/colors.dart';
import 'cut_page.dart';

/// Everything that can be done to a day, behind the three dots on its page.
class DayMenu extends StatelessWidget {
  const DayMenu({super.key, required this.day});

  final SessionSummary day;

  @override
  Widget build(BuildContext context) => PopupMenuButton<VoidCallback>(
    tooltip: S.more,
    onSelected: (action) => action(),
    itemBuilder: (_) => _DayActions(context, day, onItsPage: true).entries,
  );
}

/// The same for a day in a list, after a long press.
class DayMenuOnHold extends StatelessWidget {
  const DayMenuOnHold({super.key, required this.day, required this.child});

  final SessionSummary day;
  final Widget child;

  Future<void> _show(BuildContext context, Offset at) async {
    // What was held may be gone before its day is changed.
    final stays = Navigator.of(context).context;
    final action = await showMenuAt(context, at, _DayActions(stays, day, onItsPage: false).entries);
    action?.call();
  }

  @override
  Widget build(BuildContext context) =>
      GestureDetector(onLongPressStart: (d) => _show(context, d.globalPosition), child: child);
}

class _DayActions {
  const _DayActions(this.context, this.day, {required this.onItsPage});

  final BuildContext context;
  final SessionSummary day;

  /// Whether its page is open, which has to be left when the day is no more.
  final bool onItsPage;

  List<PopupMenuEntry<VoidCallback>> get entries => [
    PopupMenuItem(value: _rename, height: 56, child: Text(S.rename)),
    PopupMenuItem(value: _edit, height: 56, child: Text(S.edit)),
    PopupMenuItem(value: _delete, height: 56, child: Text(S.delete)),
  ];

  Future<void> _rename() => showSkiSheet<void>(
    context,
    (_) => _RenameSheet(
      name: dayTitle(day),
      onSave: (name) => context.services.sessions.rename(day.id, name),
    ),
  );

  /// The rarer things, each named in full.
  Future<void> _edit() async {
    final date = DateUtils.dateOnly(day.start.toLocal());
    final others = [
      for (final d in context.services.sessions.sessions.value)
        if (d.id != day.id && DateUtils.dateOnly(d.start.toLocal()) == date) d,
    ];
    final action = await showSkiSheet<VoidCallback>(
      context,
      (_) => _EditSheet({
        S.cutTitle: (Icons.content_cut_rounded, _cut),
        S.splitTitle: (Icons.call_split_rounded, () => _cut(split: true)),
        if (others.isNotEmpty) S.joinTitle: (Icons.call_merge_rounded, () => _join(others)),
      }),
    );
    if (context.mounted) action?.call();
  }

  Future<void> _delete() => _leaveAfter(S.dayDeleted, context.services.sessions.delete(day.id));

  Future<void> _cut({bool split = false}) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final detail = await context.services.sessions.load(day.id);
    if (detail == null || detail.points.length < 2) return;
    // It would lie over the button there, and undo something else.
    messenger.removeCurrentSnackBar();
    final undo = await navigator.push(
      MaterialPageRoute<Undo>(
        builder: (_) => CutPage(day: detail, split: split),
      ),
    );
    if (undo == null) return;
    // This day is two others now.
    if (split && onItsPage) navigator.pop();
    _offerUndo(messenger, split ? S.daySplit : S.dayCut, undo);
  }

  Future<void> _join(List<SessionSummary> others) async {
    final other = await showSkiSheet<SessionSummary>(context, (_) => _JoinSheet(others: others));
    if (other == null || !context.mounted) return;
    await _leaveAfter(S.dayJoined, context.services.sessions.join(day.id, other.id));
  }

  /// The day is no more: back to the others.
  Future<void> _leaveAfter(String done, Future<Undo?> change) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    Undo? undo;
    try {
      undo = await change;
    } on Exception {
      // Said below.
    }
    if (undo == null) {
      if (context.mounted) showMessage(context, S.editFailed);
      return;
    }
    if (onItsPage) navigator.pop();
    _offerUndo(messenger, done, undo);
  }
}

void _offerUndo(ScaffoldMessengerState messenger, String done, Undo undo) => messenger
  ..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      content: Text(done),
      duration: const Duration(seconds: 8),
      persist: false,
      action: SnackBarAction(label: S.undo, onPressed: undo),
    ),
  );

class _EditSheet extends StatelessWidget {
  const _EditSheet(this.actions);

  final Map<String, (IconData, VoidCallback)> actions;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHeader(S.edit),
      for (final MapEntry(key: title, value: (icon, action)) in actions.entries)
        ListTile(
          minTileHeight: 64,
          contentPadding: EdgeInsets.zero,
          leading: Icon(icon, size: 28),
          title: Text(title),
          onTap: () => Navigator.pop(context, action),
        ),
    ],
  );
}

/// The other recordings of the same date.
class _JoinSheet extends StatelessWidget {
  const _JoinSheet({required this.others});

  final List<SessionSummary> others;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(S.joinTitle, text: S.joinText),
        for (final d in [...others]..sort((a, b) => a.start.compareTo(b.start)))
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              minTileHeight: 72,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              shape: RoundedRectangleBorder(
                side: BorderSide(color: context.colors.line, width: 1.5),
                borderRadius: BorderRadius.circular(12),
              ),
              title: Text('${fmt.time(d.start)} – ${fmt.time(d.end)}'),
              subtitle: Text('${dayTitle(d)}  ·  ${S.runCount(d.stats.runCount)}'),
              onTap: () => Navigator.pop(context, d),
            ),
          ),
      ],
    );
  }
}

class _RenameSheet extends StatefulWidget {
  const _RenameSheet({required this.name, required this.onSave});

  final String name;
  final Future<void> Function(String name) onSave;

  @override
  State<_RenameSheet> createState() => _RenameSheetState();
}

class _RenameSheetState extends State<_RenameSheet> {
  late final _name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    if (name.isNotEmpty) await widget.onSave(name);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHeader(S.renameTitle),
      TextField(
        controller: _name,
        autofocus: true,
        maxLength: 80,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(counterText: ''),
        onSubmitted: (_) => _save(),
      ),
      const SizedBox(height: 18),
      BusyButton(label: S.save, onPressed: _save),
    ],
  );
}
