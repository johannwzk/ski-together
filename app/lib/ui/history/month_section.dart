import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/measure_text.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import '../theme/theme.dart';
import 'seasons.dart';
import 'session_page.dart';

/// One month: its sums, and its days when opened.
class MonthSection extends StatefulWidget {
  const MonthSection({
    super.key,
    required this.title,
    required this.days,
    this.initiallyOpen = false,
  });

  final String title;
  final List<SessionSummary> days;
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
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: c.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              expanded: _open,
              child: InkWell(
                onTap: () => setState(() => _open = !_open),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 14, 16),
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
                      const SizedBox(height: 10),
                      StatRow([
                        Stat(S.skiing, fmt.duration(sums.skiTime), size: 26),
                        Stat(S.skiDistance, fmt.far(sums.skiDistanceM), size: 26),
                        Stat(S.maxSpeed, fmt.speed(sums.maxSpeed), size: 26),
                      ]),
                    ],
                  ),
                ),
              ),
            ),
            if (_open)
              for (final d in widget.days) _DayTile(day: d),
          ],
        ),
      ),
    );
  }
}

class _DayTile extends StatelessWidget {
  const _DayTile({required this.day});

  final SessionSummary day;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fmt = context.fmt;
    final text = Theme.of(context).textTheme;
    final date = day.start.toLocal();
    final s = day.stats;
    return InkWell(
      onTap: () =>
          Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SessionPage(id: day.id))),
      child: Container(
        margin: const EdgeInsets.only(left: 20),
        padding: const EdgeInsets.fromLTRB(0, 14, 14, 14),
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.line)),
        ),
        child: Row(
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dayTitle(day),
                    style: text.titleSmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      S.runCount(s.runCount),
                      '${fmt.far(s.skiDistanceM)}',
                      '${fmt.speed(s.maxSpeed)}',
                    ].join('  ·  '),
                    style: text.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            MeasureText(fmt.ele(s.descentM), size: 26),
            Icon(Icons.chevron_right_rounded, color: c.soft),
          ],
        ),
      ),
    );
  }
}
