import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/busy_button.dart';
import '../common/measure_text.dart';
import '../common/section.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../settings/settings_page.dart';
import '../strings.dart';
import '../theme/colors.dart';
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

  Future<void> _import() async {
    try {
      final result = await context.services.sessions.importGpx();
      if (result != null && mounted) showMessage(context, S.importDone(result));
    } on Exception {
      if (mounted) showMessage(context, S.importFailed);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: context.services.sessions.sessions,
    builder: (context, days, _) => Scaffold(
      appBar: AppBar(
        title: const Text(S.tabHistory),
        toolbarHeight: 72,
        backgroundColor: context.colors.surface,
        actions: [
          if (days.isNotEmpty)
            IconButton(
              tooltip: S.importGpx,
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
    return ListView(
      children: [
        Section(
          child: _SeasonTotals(
            seasons: seasons.keys.toList(),
            season: season,
            totals: Totals(seasons[season]!),
            onSeason: (s) => setState(() => _picked = s),
          ),
        ),
        for (final (i, m) in months.entries.indexed)
          MonthSection(
            key: ValueKey(m.key),
            title: S.months[m.key.$2 - 1],
            days: m.value,
            initiallyOpen: i == 0,
          ),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: SectionTitle(S.season(season))),
            if (seasons.length > 1) ...[
              IconButton(
                tooltip: S.earlier,
                onPressed: index == seasons.length - 1 ? null : () => onSeason(seasons[index + 1]),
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
        StatRow([
          Stat(S.days, fmt.count(totals.dayCount), size: 46),
          Stat(S.descentLabel, fmt.ele(totals.descentM), size: 46),
        ]),
        const SizedBox(height: 16),
        StatRow([
          Stat(S.skiDistance, fmt.far(totals.skiDistanceM)),
          Stat(S.runs, fmt.count(totals.runCount)),
          Stat(S.maxSpeed, fmt.speed(totals.maxSpeed)),
        ]),
      ],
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
            BusyButton(label: S.importGpx, onPressed: onImport),
          ],
        ),
      ),
    );
  }
}
