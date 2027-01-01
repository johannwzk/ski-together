import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/section.dart';
import '../common/sheets.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';

/// The way to the bin below all days. Nothing while it is empty.
class DeletedDaysTile extends StatelessWidget {
  const DeletedDaysTile({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: context.services.sessions.deleted,
    builder: (context, deleted, _) => deleted.isEmpty
        ? const SizedBox.shrink()
        : Section(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: Text(S.binTitle),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const DeletedDaysPage()),
              ),
            ),
          ),
  );
}

/// The days that were deleted lately, to bring them back.
class DeletedDaysPage extends StatelessWidget {
  const DeletedDaysPage({super.key});

  Future<void> _bringBack(BuildContext context, SessionSummary day) async {
    showMessage(context, S.dayBack);
    await context.services.sessions.bringBack(day.id);
    if (context.mounted) _leaveWhenEmpty(context);
  }

  Future<void> _deleteForGood(BuildContext context, SessionSummary day) async {
    final sure = await confirm(
      context,
      title: S.deleteForGoodTitle,
      text: '${dayTitle(day)}, ${context.fmt.date(day.start)}',
      action: S.deleteForGood,
      keep: S.cancel,
      dangerous: true,
    );
    if (!sure || !context.mounted) return;
    await context.services.sessions.deleteForGood(day.id);
    if (context.mounted) _leaveWhenEmpty(context);
  }

  static void _leaveWhenEmpty(BuildContext context) {
    if (context.services.sessions.deleted.value.isEmpty) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.binTitle)),
    body: ValueListenableBuilder(
      valueListenable: context.services.sessions.deleted,
      builder: (context, deleted, _) => ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: Text(S.binText(keepDeleted.inDays)),
          ),
          for (final d in deleted)
            _Deleted(
              d,
              key: ValueKey(d.day.id),
              onBringBack: () => _bringBack(context, d.day),
              onDelete: () => _deleteForGood(context, d.day),
            ),
        ],
      ),
    ),
  );
}

class _Deleted extends StatelessWidget {
  const _Deleted(this.deleted, {super.key, required this.onBringBack, required this.onDelete});

  final DeletedDay deleted;
  final VoidCallback onBringBack, onDelete;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final text = Theme.of(context).textTheme;
    final DeletedDay(:day, :at) = deleted;
    final title = dayTitle(day);
    return Section(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: text.titleMedium),
          const SizedBox(height: 2),
          Text(
            facts([
              fmt.date(day.start),
              if (day.areaName case final area? when area != title) area,
              if (context.shows(ShownPart.descent)) ...[
                '${fmt.ele(day.stats.descentM)}',
                S.runCount(day.stats.runCount),
              ],
            ]),
          ),
          const SizedBox(height: 2),
          Text(
            S.keptUntil(fmt.date(at.add(keepDeleted))),
            style: text.bodySmall!.copyWith(color: context.colors.soft),
          ),
          const SizedBox(height: 14),
          OutlinedButton(onPressed: onBringBack, child: Text(S.bringBack)),
          const SizedBox(height: 4),
          TextButton(onPressed: onDelete, child: Text(S.deleteForGood)),
        ],
      ),
    );
  }
}
