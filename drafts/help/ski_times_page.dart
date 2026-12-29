import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../common/section.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import 'issue_row.dart';

void openSkiTimes(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const SkiTimesPage()));

/// "9:00", from minutes after midnight.
String minuteOfDay(Fmt fmt, int minutes) => fmt.time(DateTime(2000, 1, 1, 0, minutes));

/// The way to the page, saying what is set. Nothing where the phone cannot do it.
class SkiTimesTile extends StatelessWidget {
  const SkiTimesTile({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.services.skiTimes;
    if (controller == null) return const SizedBox.shrink();
    final fmt = context.fmt;
    return ValueListenableBuilder(
      valueListenable: controller.times,
      builder: (context, times, _) => ListTile(
        title: Text(S.skiTimes),
        subtitle: Text(
          times == null
              ? S.skiTimesOff
              : S.skiTimesFromTo(minuteOfDay(fmt, times.from), minuteOfDay(fmt, times.to)),
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => openSkiTimes(context),
      ),
    );
  }
}

/// When the phone records by itself: one switch, and the times when they do not fit.
class SkiTimesPage extends StatefulWidget {
  const SkiTimesPage({super.key});

  @override
  State<SkiTimesPage> createState() => _SkiTimesPageState();
}

class _SkiTimesPageState extends State<SkiTimesPage> {
  late final SkiTimesController _controller = context.services.skiTimes!;
  late final AppLifecycleListener _lifecycle;
  List<RecordingIssue> _missing = const [];

  /// So long at least, whatever is chosen.
  static const _shortest = 30;
  static const _lastMinute = 24 * 60 - 1;

  @override
  void initState() {
    super.initState();
    // Permissions are given in the settings of the phone.
    _lifecycle = AppLifecycleListener(onResume: _check);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _check();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final missing = await _controller.missing();
    if (mounted) setState(() => _missing = missing);
  }

  Future<void> _save(SkiTimes? times) async {
    await _controller.save(times);
    await _check();
  }

  Future<void> _fix(RecordingIssue issue) async {
    await context.services.recorder.fixIssue(issue);
    await _check();
  }

  Future<int?> _pickTime(int minutes) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60),
    );
    return picked == null ? null : picked.hour * 60 + picked.minute;
  }

  Future<void> _pickFrom(SkiTimes times) async {
    final picked = await _pickTime(times.from);
    if (picked == null) return;
    final from = picked.clamp(0, _lastMinute - _shortest);
    await _save(
      SkiTimes(
        from: from,
        to: times.to < from + _shortest ? from + _shortest : times.to,
        lastDay: times.lastDay,
      ),
    );
  }

  Future<void> _pickTo(SkiTimes times) async {
    final picked = await _pickTime(times.to);
    if (picked == null) return;
    final to = picked.clamp(_shortest, _lastMinute);
    await _save(
      SkiTimes(
        from: times.from > to - _shortest ? to - _shortest : times.from,
        to: to,
        lastDay: times.lastDay,
      ),
    );
  }

  Future<void> _pickLastDay(SkiTimes times) async {
    final today = DateUtils.dateOnly(uiNow().toLocal());
    final picked = await showDatePicker(
      context: context,
      initialDate: times.lastDay.isBefore(today) ? today : times.lastDay,
      firstDate: today,
      lastDate: DateTime(today.year + 1, today.month, today.day),
    );
    if (picked == null) return;
    await _save(SkiTimes(from: times.from, to: times.to, lastDay: picked));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(S.skiTimes)),
    body: ValueListenableBuilder(
      valueListenable: _controller.times,
      builder: (context, times, _) {
        final fmt = context.fmt;
        final shown = times ?? _controller.suggestion;
        final (from, to) = (minuteOfDay(fmt, shown.from), minuteOfDay(fmt, shown.to));
        final text = Theme.of(context).textTheme;
        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Section(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  children: [
                    SwitchListTile(
                      value: times != null,
                      onChanged: (on) => _save(on ? _controller.suggestion : null),
                      title: Text(S.skiTimes),
                      subtitle: Text(S.skiTimesText(from, to)),
                    ),
                    if (times != null) ...[
                      _Pick(S.skiTimesFrom, from, () => _pickFrom(times)),
                      _Pick(S.skiTimesTo, to, () => _pickTo(times)),
                      _Pick(S.skiTimesLastDay, fmt.date(times.lastDay), () => _pickLastDay(times)),
                    ],
                  ],
                ),
              ),
            ),
            if (times != null && _missing.isNotEmpty)
              Section(
                title: S.skiTimesMissing,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Text(S.skiTimesMissingText(from), style: text.bodyLarge),
                    ),
                    for (final issue in _missing) IssueRow(issue, onFix: () => _fix(issue)),
                  ],
                ),
              ),
            Section(
              title: S.goodToKnow,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final line in S.skiTimesNotes(to))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(line, style: text.bodyLarge),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// A value of the ski times that opens its picker.
class _Pick extends StatelessWidget {
  const _Pick(this.title, this.value, this.onTap);

  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    minTileHeight: 60,
    title: Text(title),
    trailing: Text(value, style: Theme.of(context).textTheme.titleMedium),
    onTap: onTap,
  );
}
