import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/section.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';

/// The background map of one ski area, kept on the phone.
class OfflineMapSection extends StatelessWidget {
  const OfflineMapSection({super.key});

  @override
  Widget build(BuildContext context) {
    final offline = context.services.offlineMap;
    return Section(
      title: S.offlineTitle,
      child: ValueListenableBuilder(
        valueListenable: offline.view,
        builder: (context, map, _) {
          final loading = map.loading;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              if (map.kept case final kept?)
                _Entry(kept.name, S.offlineKept(kept.megabytes, context.fmt.date(map.keptAt!))),
              if (loading != null) ...[
                _Entry(S.offlineLoading(loading.name)),
                LinearProgressIndicator(value: map.progress, minHeight: 8),
              ] else if (map.failed case final failed?)
                _Entry.failed(
                  S.offlineFailed(failed.name),
                  map.storageFull ? S.offlineFullText : S.offlineFailedText,
                ),
              if (map.kept == null && map.here == null && loading == null && map.failed == null)
                Text(S.offlineNowhere, style: Theme.of(context).textTheme.bodyMedium)
              else
                Text(S.offlineContents, style: Theme.of(context).textTheme.bodySmall),
              ..._buttons(offline, map),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _buttons(OfflineMapController offline, OfflineMapView map) {
    final OfflineMapView(:here, :kept, :failed) = map;
    if (map.loading != null) {
      return [OutlinedButton(onPressed: offline.remove, child: Text(S.cancel))];
    }
    final elsewhere = here != null && here.id != kept?.id && here.id != failed?.id;
    return [
      if (failed != null)
        FilledButton(onPressed: () => offline.keep(failed), child: Text(S.tryAgain)),
      if (elsewhere)
        OutlinedButton(
          onPressed: () => offline.keep(here),
          child: Text(S.offlineKeepArea(here.name, here.megabytes), textAlign: TextAlign.center),
        ),
      if (kept != null)
        Row(
          spacing: 10,
          children: [
            Expanded(
              child: OutlinedButton(onPressed: () => offline.keep(kept), child: Text(S.refresh)),
            ),
            Expanded(
              child: OutlinedButton(onPressed: offline.remove, child: Text(S.remove)),
            ),
          ],
        ),
    ];
  }
}

class _Entry extends StatelessWidget {
  const _Entry(this.title, [this.text = '']) : failed = false;
  const _Entry.failed(this.title, this.text) : failed = true;

  final String title;
  final String text;
  final bool failed;

  @override
  Widget build(BuildContext context) {
    final styles = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: styles.titleSmall!.copyWith(color: failed ? context.colors.danger : null),
        ),
        if (text.isNotEmpty) Text(text, style: styles.bodySmall),
      ],
    );
  }
}
