import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../common/bottom_bar.dart';
import '../common/one_line.dart';
import '../common/section.dart';
import '../day/ski_plan.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import 'choice.dart';
import 'day_picker.dart';
import 'issue_row.dart';

Future<void> openSkiTimes(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const SkiTimesPage()));

/// Whoever has set the times or closed the offer is not asked again.
void noMoreSkiTimesOffer(SettingsStore store) {
  final settings = store.settings.value;
  if (!settings.skiTimesAsked) store.update(settings.copyWith(skiTimesAsked: true));
}

/// "9:00", from minutes after midnight.
String minuteOfDay(Fmt fmt, int minutes) => fmt.time(DateTime(2000, 1, 1, 0, minutes));

/// "Every day from 9:00 to 16:00".
String skiTimesLine(Fmt fmt, SkiTimes times) =>
    S.skiTimesFromTo(times.days, minuteOfDay(fmt, times.from), minuteOfDay(fmt, times.to));

/// What happens instead while the app cannot start by itself.
String missingText(Fmt fmt, SkiPlan plan) => plan.canAsk
    ? S.skiTimesMissingText(minuteOfDay(fmt, plan.times.from))
    : S.skiTimesMissingNoNotice;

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
        subtitle: Text(times == null ? S.skiTimesOff : skiTimesLine(fmt, times)),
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
    noMoreSkiTimesOffer(context.services.settings);
    await _controller.save(times);
    await _check();
  }

  Future<void> _change(SkiTimes times, {int? from, int? to, Set<int>? days, DateTime? lastDay}) =>
      _save(
        SkiTimes(
          from: from ?? times.from,
          to: to ?? times.to,
          days: days ?? times.days,
          lastDay: lastDay ?? times.lastDay,
        ),
      );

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
    await _change(times, from: from, to: math.max(times.to, from + _shortest));
  }

  Future<void> _pickTo(SkiTimes times) async {
    final picked = await _pickTime(times.to);
    if (picked == null) return;
    final to = picked.clamp(_shortest, _lastMinute);
    await _change(times, from: math.min(times.from, to - _shortest), to: to);
  }

  Future<void> _pickLastDay(SkiTimes times) async {
    final today = DateUtils.dateOnly(uiNow().toLocal());
    final picked = await showDatePicker(
      context: context,
      initialDate: times.lastDay.isBefore(today) ? today : times.lastDay,
      firstDate: today,
      lastDate: DateTime(today.year + 1, today.month, today.day),
    );
    if (picked != null) await _change(times, lastDay: picked);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: OneLine(S.skiTimes)),
    bottomNavigationBar: const DoneBar(),
    body: ValueListenableBuilder(
      valueListenable: _controller.times,
      builder: (context, times, _) {
        final fmt = context.fmt;
        final shown = times ?? _controller.suggestion;
        final (from, to) = (minuteOfDay(fmt, shown.from), minuteOfDay(fmt, shown.to));
        final plan = SkiPlan(shown, now: uiNow(), missing: _missing);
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
                      subtitle: Text(S.skiTimesText(shown.days, from, to)),
                    ),
                    if (times != null) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 2),
                              child: ChoiceLabel(S.skiTimesDays),
                            ),
                            DayPicker(
                              days: times.days,
                              onChanged: (days) => _change(times, days: days),
                            ),
                          ],
                        ),
                      ),
                      _Pick(S.skiTimesFrom, from, () => _pickFrom(times)),
                      _Pick(S.skiTimesTo, to, () => _pickTo(times)),
                      _Pick(
                        S.skiTimesLastDay,
                        S.date(times.lastDay, withYear: false),
                        () => _pickLastDay(times),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (times != null && !plan.canStart)
              Section(
                title: S.skiTimesMissing,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Text(missingText(fmt, plan), style: text.bodyLarge),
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
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(width: 6),
        const Icon(Icons.chevron_right_rounded),
      ],
    ),
    onTap: onTap,
  );
}
