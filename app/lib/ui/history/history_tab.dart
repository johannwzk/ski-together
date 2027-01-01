import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/busy_button.dart';
import '../common/hideable.dart';
import '../common/measure_text.dart';
import '../common/section.dart';
import '../services.dart';
import '../settings/settings_page.dart';
import '../strings.dart';
import '../theme/theme.dart';
import 'bests_page.dart';
import 'deleted_days.dart';
import 'import_sheet.dart';
import 'month_section.dart';
import 'seasons.dart';

/// All days on this phone: a season's sums, then its months with their days.
class HistoryTab extends StatefulWidget {
  const HistoryTab({super.key});

  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  int? _picked;

  Future<void> _import() => importDays(context, context.services.sessions);

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: context.services.sessions.sessions,
    builder: (context, days, _) => Scaffold(
      appBar: AppBar(
        title: Text(S.tabHistory),
        actions: [
          if (days.isNotEmpty)
            IconButton(
              tooltip: S.importDays,
              onPressed: _import,
              icon: const Icon(Icons.file_download_outlined, size: 28),
            ),
          const SettingsButton(),
        ],
      ),
      body: days.isEmpty ? _Empty(onImport: _import) : _list(context, days),
    ),
  );

  Widget _list(BuildContext context, List<SessionSummary> days) {
    final seasons = groupDays(days, seasonOf);
    final season = seasons.containsKey(_picked) ? _picked! : seasons.keys.first;
    final months = groupDays(seasons[season]!, (t) => (t.toLocal().year, t.toLocal().month));
    final totals = Totals(seasons[season]!);
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        HeaderBlock(
          child: _SeasonTotals(
            seasons: seasons.keys.toList(),
            season: season,
            totals: totals,
            onSeason: (s) => setState(() => _picked = s),
          ),
        ),
        if (totals.runCount > 0 && context.shows(ShownPart.bests))
          Hideable(ShownPart.bests, child: BestsTile(season: season)),
        for (final (i, m) in months.entries.indexed)
          MonthSection(
            key: ValueKey(m.key),
            title: S.monthTitle(m.key.$2),
            days: m.value,
            mostDescentM: totals.mostDescentM,
            // The sums of an only month are those of the season above.
            sums: months.length > 1,
            initiallyOpen: i == 0,
          ),
        const DeletedDaysTile(),
      ],
    );
  }
}

class _SeasonTotals extends StatelessWidget {
  const _SeasonTotals({
    required this.seasons,
    required this.season,
    required this.totals,
    required this.onSeason,
  });

  final List<int> seasons;
  final int season;
  final Totals totals;
  final ValueChanged<int> onSeason;

  @override
  Widget build(BuildContext context) {
    final fmt = context.fmt;
    final index = seasons.indexOf(season);
    final speed = context.shows(ShownPart.speed), distance = context.shows(ShownPart.distance);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: SectionTitle(S.season(season))),
              if (seasons.length > 1) ...[
                IconButton(
                  tooltip: S.earlier,
                  onPressed: index == seasons.length - 1
                      ? null
                      : () => onSeason(seasons[index + 1]),
                  icon: const Icon(Icons.chevron_left_rounded, size: 34),
                ),
                IconButton(
                  tooltip: S.laterOn,
                  onPressed: index == 0 ? null : () => onSeason(seasons[index - 1]),
                  icon: const Icon(Icons.chevron_right_rounded, size: 34),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (!context.shows(ShownPart.descent))
            StatRow([
              Stat(S.days, fmt.count(totals.dayCount), size: 42),
              if (speed) Stat(S.maxSpeed, fmt.speed(totals.maxSpeed), size: 42),
              if (distance) Stat(S.skiDistance, fmt.far(totals.skiDistanceM), size: 42),
            ])
          else ...[
            Row(
              children: [
                Expanded(flex: 2, child: Stat(S.days, fmt.count(totals.dayCount), size: 56)),
                Expanded(flex: 5, child: Stat(S.descentLabel, fmt.ele(totals.descentM), size: 56)),
              ],
            ),
            const SizedBox(height: 16),
            StatRow([
              if (distance) Stat(S.skiDistance, fmt.far(totals.skiDistanceM)),
              Stat(S.runs, fmt.count(totals.runCount)),
              if (speed) Stat(S.maxSpeed, fmt.speed(totals.maxSpeed)),
            ]),
          ],
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onImport});

  final Future<void> Function() onImport;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(S.historyEmptyTitle, style: text.headlineMedium),
            const SizedBox(height: 10),
            Text(S.historyEmptyText, style: text.bodyLarge),
            const SizedBox(height: 26),
            BusyButton(label: S.importDays, onPressed: onImport),
            const SizedBox(height: 12),
            const DeletedDaysTile(),
          ],
        ),
      ),
    );
  }
}
