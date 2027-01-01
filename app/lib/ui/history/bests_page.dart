import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/header_title.dart';
import '../common/measure_text.dart';
import '../common/section.dart';
import '../day/segment_page.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../theme/map_colors.dart';
import 'bests.dart';
import 'day_track.dart';
import 'seasons.dart';
import 'session_page.dart';

/// The way to the bests of a season.
class BestsTile extends StatelessWidget {
  const BestsTile({super.key, required this.season});

  final int season;

  @override
  Widget build(BuildContext context) => Section(
    padding: EdgeInsets.zero,
    child: ListTile(
      leading: const Icon(Icons.emoji_events_outlined),
      title: Text(S.bests),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => BestsPage(season: season)),
      ),
    ),
  );
}

/// The best day and the best runs of a season, and every piste with how often
/// and how fast it was skied. Each leads to where it was; what is cut or deleted
/// there no longer counts here.
class BestsPage extends StatefulWidget {
  const BestsPage({super.key, required this.season});

  final int season;

  @override
  State<BestsPage> createState() => _BestsPageState();
}

class _BestsPageState extends State<BestsPage> {
  SessionStore? _sessions;
  late Future<Bests> _bests;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_sessions != null) return;
    _sessions = context.services.sessions..sessions.addListener(_findAgain);
    _bests = _find();
  }

  @override
  void dispose() {
    _sessions?.sessions.removeListener(_findAgain);
    super.dispose();
  }

  void _findAgain() {
    setState(() {
      _bests = _find();
    });
  }

  Future<Bests> _find() async {
    final days = [
      for (final d in _sessions!.sessions.value)
        if (seasonOf(d.start) == widget.season) d,
    ];
    return Bests(days, await _sessions!.segmentsOf([for (final d in days) d.id]));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: HeaderTitle(S.bests, below: S.season(widget.season))),
    body: FutureBuilder(
      future: _bests,
      builder: (context, loaded) => switch (loaded.data) {
        final bests? => _content(context, bests),
        // Days of an older version are looked at again, which takes a moment.
        null => const Center(child: CircularProgressIndicator()),
      },
    ),
  );

  Widget _content(BuildContext context, Bests bests) {
    final fmt = context.fmt;
    final day = bests.mostDescent;
    final areas = <String?, List<PisteBest>>{};
    for (final p in bests.pistes) {
      areas.putIfAbsent(p.areaName, () => []).add(p);
    }
    Widget run(
      String label,
      BestRun? best,
      Measure Function(BestRun) measure, {
      VoidCallback? onTap,
    }) => best == null
        ? const SizedBox.shrink()
        : _Best(
            label: label,
            measure: measure(best),
            day: best.day,
            onTap: onTap ?? () => _openRun(context, best),
          );
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        Section(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            children: [
              StatRow([
                if (day == null)
                  const SizedBox.shrink()
                else
                  _Best(
                    label: S.bestDay,
                    measure: fmt.ele(day.stats.descentM),
                    day: day,
                    onTap: () => openSession(context, day.id),
                  ),
                run(
                  S.fastestRun,
                  bests.fastest,
                  (b) => fmt.speed(b.run.maxSpeed),
                  onTap: () => openSession(context, bests.fastest!.day.id, atTopSpeed: true),
                ),
              ]),
              StatRow([
                run(S.longestRun, bests.longest, (b) => fmt.distance(b.run.distanceM)),
                if (context.shows(ShownPart.steepness))
                  run(S.steepestRun, bests.steepest, (b) => fmt.slope(b.run.maxSlopeDeg)),
              ]),
            ],
          ),
        ),
        for (final MapEntry(key: name, value: pistes) in areas.entries)
          Section(
            title: name,
            padding: const EdgeInsets.fromLTRB(0, 12, 0, 8),
            child: Column(children: [for (final p in pistes) _PisteTile(p)]),
          ),
      ],
    );
  }
}

/// Opens a run of a saved day.
Future<void> _openRun(BuildContext context, BestRun best) async {
  final day = await context.services.sessions.load(best.day.id);
  if (day == null || !context.mounted || best.index >= day.segments.length) return;
  final track = DayTrack(day.points, day.segments, heights: day.heights);
  await openSegment(context, track, best.index);
}

class _Best extends StatelessWidget {
  const _Best({required this.label, required this.measure, required this.day, required this.onTap});

  final String label;
  final Measure measure;
  final SessionSummary day;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stat(label, measure, size: 26),
              Text(context.fmt.date(day.start), style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _PisteTile extends StatelessWidget {
  const _PisteTile(this.best);

  final PisteBest best;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final fastest = best.fastest;
    return InkWell(
      onTap: fastest == null ? null : () => _openRun(context, fastest),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        child: IntrinsicHeight(
          child: Row(
            children: [
              Container(
                width: 6,
                color: difficultyColor(best.piste.difficulty, dark: context.isDark),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(rideTitle(best.piste), style: text.titleSmall),
                    Text(S.runCount(best.count), style: text.bodySmall),
                  ],
                ),
              ),
              if (fastest != null) ...[
                const SizedBox(width: 10),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(S.upTo('${context.fmt.speed(best.maxSpeed)}'), style: text.titleMedium),
                    Text(context.fmt.date(fastest.day.start), style: text.bodySmall),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
