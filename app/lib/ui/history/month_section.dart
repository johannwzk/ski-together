import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/measure_text.dart';
import '../common/section.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import 'edit/day_menu.dart';
import 'seasons.dart';
import 'session_page.dart';

/// One month: its sums, and its days when opened.
class MonthSection extends StatefulWidget {
  const MonthSection({
    super.key,
    required this.title,
    required this.days,
    required this.mostDescentM,
    this.sums = true,
    this.initiallyOpen = false,
  });

  final String title;
  final List<SessionSummary> days;

  /// The season's best day fills the bars.
  final double mostDescentM;
  final bool sums;
  final bool initiallyOpen;

  @override
  State<MonthSection> createState() => _MonthSectionState();
}

class _MonthSectionState extends State<MonthSection> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fmt = context.fmt;
    final text = Theme.of(context).textTheme;
    final sums = Totals(widget.days);
    final stats = [
      if (context.shows(ShownPart.time)) Stat(S.skiing, fmt.duration(sums.skiTime), size: 26),
      if (context.shows(ShownPart.distance))
        Stat(S.skiDistance, fmt.far(sums.skiDistanceM), size: 26),
      if (context.shows(ShownPart.speed)) Stat(S.maxSpeed, fmt.speed(sums.maxSpeed), size: 26),
    ];
    return Padding(
      padding: Section.margin,
      child: Material(
        color: c.surface,
        shape: Section.shape,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              expanded: _open,
              child: InkWell(
                onTap: () => setState(() => _open = !_open),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(widget.title, style: text.titleMedium)),
                          Text(S.dayCount(sums.dayCount), style: text.bodyMedium),
                          const SizedBox(width: 4),
                          Icon(
                            _open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                            size: 30,
                          ),
                        ],
                      ),
                      if (widget.sums && stats.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        StatRow(stats),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            if (_open)
              for (final d in widget.days) _DayTile(day: d, mostDescentM: widget.mostDescentM),
          ],
        ),
      ),
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({required this.day, required this.mostDescentM});

  final SessionSummary day;
  final double mostDescentM;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fmt = context.fmt;
    final text = Theme.of(context).textTheme;
    final date = day.start.toLocal();
    final s = day.stats;
    final title = dayTitle(day);
    final descent = context.shows(ShownPart.descent),
        distance = context.shows(ShownPart.distance),
        speed = context.shows(ShownPart.speed);
    final content = InkWell(
      onTap: () => openSession(context, day.id),
      child: Container(
        margin: const EdgeInsets.only(left: 16),
        padding: const EdgeInsets.fromLTRB(0, 14, 16, 14),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.line)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 46),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${date.day}', style: SkiText.digits(32, color: c.ink)),
                  Text(S.weekdays[date.weekday - 1], style: text.labelMedium),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: text.titleSmall,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (descent || distance) ...[
                        const SizedBox(width: 12),
                        MeasureText(
                          descent ? fmt.ele(s.descentM) : fmt.far(s.skiDistanceM),
                          size: 26,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (descent) ...[
                    _Bar(share: mostDescentM == 0 ? 0 : s.descentM / mostDescentM),
                    const SizedBox(height: 7),
                  ],
                  Text(
                    facts([
                      if (day.areaName case final area? when area != title) area,
                      if (descent) ...[
                        S.runCount(s.runCount),
                        if (distance) fmt.far(s.skiDistanceM),
                        if (speed) fmt.speed(s.maxSpeed),
                      ] else if (speed)
                        S.upTo('${fmt.speed(s.maxSpeed)}'),
                    ]),
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return DayMenuOnHold(day: day, child: content);
  }
}

/// How much of the season's best day a day has reached.
class _Bar extends StatelessWidget {
  const _Bar({required this.share});

  final double share;

  @override
  Widget build(BuildContext context) => Container(
    height: 8,
    alignment: Alignment.centerLeft,
    decoration: BoxDecoration(color: context.colors.sunken, borderRadius: BorderRadius.circular(4)),
    child: FractionallySizedBox(
      widthFactor: share.clamp(0.02, 1),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.colors.run,
          borderRadius: BorderRadius.circular(4),
        ),
        child: const SizedBox.expand(),
      ),
    ),
  );
}
