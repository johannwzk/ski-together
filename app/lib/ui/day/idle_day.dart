import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../common/section.dart';
import '../history/session_page.dart';
import '../services.dart';
import '../settings/ski_times_page.dart';
import '../strings.dart';
import 'dashboard.dart';
import 'simple_numbers.dart';
import 'ski_plan.dart';
import 'ski_plan_builder.dart';

/// Before the first lift, or after the day was ended.
class IdleDay extends StatelessWidget {
  const IdleDay({super.key});

  @override
  Widget build(BuildContext context) => SkiPlanBuilder(
    builder: (context, plan) => ValueListenableBuilder(
      valueListenable: context.services.sessions.sessions,
      builder: (context, sessions, _) {
        final now = uiNow().toLocal();
        final today = sessions
            .where((s) => DateUtils.isSameDay(s.start.toLocal(), now))
            .firstOrNull;
        return today == null ? _Before(plan) : _After(today, plan);
      },
    ),
  );
}

/// The day that was saved today.
class _After extends StatelessWidget {
  const _After(this.today, this.plan);

  final SessionSummary today;
  final SkiPlan? plan;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.only(bottom: 20),
    children: [
      if (context.simple)
        SimpleNumbers(stats: today.stats)
      else
        Dashboard(
          live: LiveSnapshot(status: RecorderStatus.idle, stats: today.stats),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        child: OutlinedButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => SessionPage(id: today.id)),
          ),
          child: Text(S.showDay),
        ),
      ),
      if (plan != null) _Next(plan!) else const _Offer(),
    ],
  );
}

class _Before extends StatelessWidget {
  const _Before(this.plan);

  final SkiPlan? plan;

  @override
  Widget build(BuildContext context) {
    final plan = this.plan;
    final text = Theme.of(context).textTheme;
    final ahead = plan != null && plan.ahead;
    final (title, below) = ahead ? _today(context, plan) : (S.dayIdleTitle, S.dayIdleText);
    return CustomScrollView(
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: text.headlineMedium),
                      const SizedBox(height: 10),
                      Text(below, style: text.bodyLarge),
                      if (ahead) ...[const SizedBox(height: 22), _Change(plan)],
                    ],
                  ),
                ),
              ),
              if (plan != null && !ahead) ...[_Next(plan), const SizedBox(height: 12)],
            ],
          ),
        ),
      ],
    );
  }

  static (String, String) _today(BuildContext context, SkiPlan plan) {
    final from = minuteOfDay(context.fmt, plan.times.from);
    if (plan.skippedToday) return (S.skiTimesSkipped, S.skiTimesSkippedText);
    if (!plan.canStart) return (S.skiTimesMissing, missingText(context.fmt, plan));
    return (S.skiTimesToday(from), S.skiTimesTodayText);
  }
}

/// What can be changed about today before it starts.
class _Change extends StatelessWidget {
  const _Change(this.plan);

  final SkiPlan plan;

  @override
  Widget build(BuildContext context) {
    final skiTimes = context.services.skiTimes!;
    if (!plan.skippedToday && !plan.canStart) {
      return FilledButton(onPressed: () => openSkiTimes(context), child: Text(S.fix));
    }
    final skip = !plan.skippedToday;
    return OutlinedButton(
      onPressed: () => skiTimes.skipToday(skip),
      child: Text(skip ? S.skipToday : S.startAfterAll(minuteOfDay(context.fmt, plan.times.from))),
    );
  }
}

/// When it starts by itself again. Opens the page with the times.
class _Next extends StatelessWidget {
  const _Next(this.plan);

  final SkiPlan plan;

  @override
  Widget build(BuildContext context) {
    final next = plan.next;
    if (next == null) return const SizedBox.shrink();
    final from = minuteOfDay(context.fmt, plan.times.from);
    return plan.canStart
        ? _Tile(plan.nextIsTomorrow ? S.skiTimesTomorrow(from) : S.skiTimesNext(next.weekday, from))
        : _Tile(S.skiTimesMissing, text: missingText(context.fmt, plan));
  }
}

/// On the evening of a day that was started by hand, until it is answered.
class _Offer extends StatelessWidget {
  const _Offer();

  @override
  Widget build(BuildContext context) {
    final suggestion = context.services.skiTimes?.suggestion;
    if (suggestion == null || context.settings.skiTimesAsked) return const SizedBox.shrink();
    return Section(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            contentPadding: const EdgeInsets.fromLTRB(16, 4, 4, 0),
            title: Text(S.skiTimesOffer),
            subtitle: Text(skiTimesLine(context.fmt, suggestion)),
            trailing: IconButton(
              tooltip: S.notNow,
              onPressed: () => noMoreSkiTimesOffer(context.services.settings),
              icon: const Icon(Icons.close_rounded),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
            child: TextButton.icon(
              onPressed: () => openSkiTimes(context),
              icon: const Icon(Icons.chevron_right_rounded),
              iconAlignment: IconAlignment.end,
              label: Text(S.skiTimesChoose),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.title, {this.text});

  final String title;
  final String? text;

  @override
  Widget build(BuildContext context) => Section(
    padding: EdgeInsets.zero,
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      title: Text(title),
      subtitle: text == null ? null : Text(text!),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => openSkiTimes(context),
    ),
  );
}
