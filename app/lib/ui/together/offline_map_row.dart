import 'package:material_ui/material_ui.dart';

import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';

/// Asks once whether to keep the map of this ski area for places without
/// reception, then shows how far it is. Nothing at all most of the time.
class OfflineMapRow extends StatelessWidget {
  const OfflineMapRow({super.key});

  @override
  Widget build(BuildContext context) {
    final offline = context.services.offlineMap;
    return ValueListenableBuilder(
      valueListenable: offline.view,
      builder: (context, map, _) => switch (map) {
        _ when map.loading != null => _Row(
          icon: Icons.download_rounded,
          title: S.offlineLoading(map.loading!.name),
          progress: map.progress,
          close: S.cancel,
          onClose: offline.remove,
        ),
        _ when map.failed != null => _Row(
          icon: Icons.cloud_off_rounded,
          title: S.offlineFailed(map.failed!.name),
          text: map.storageFull ? S.offlineFullText : null,
          action: S.tryAgain,
          onAction: () => offline.keep(map.failed!),
          close: S.notNow,
          onClose: offline.dismissOffer,
        ),
        _ when map.offer && map.here != null => _Row(
          icon: Icons.download_rounded,
          title: S.offlineOffer(map.here!.name),
          text: S.offlineOfferText(map.here!.megabytes),
          action: S.offlineKeep,
          onAction: () => offline.keep(map.here!),
          close: S.notNow,
          onClose: offline.dismissOffer,
        ),
        _ => const SizedBox.shrink(),
      },
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    this.text,
    this.progress,
    this.action,
    this.onAction,
    required this.close,
    required this.onClose,
  });

  final IconData icon;
  final String title;
  final String? text;
  final double? progress;
  final String? action;
  final VoidCallback? onAction;

  /// What the cross at the end does.
  final String close;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final styles = Theme.of(context).textTheme;
    final button = action == null ? null : TextButton(onPressed: onAction, child: Text(action!));
    // Beside large letters the button leaves too little room for them.
    final below = MediaQuery.textScalerOf(context).scale(1) > 1.15;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 8, 6),
      child: Row(
        children: [
          Icon(icon, size: 24, color: context.colors.soft),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: styles.titleSmall),
                if (text != null) Text(text!, style: styles.bodySmall),
                if (progress != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 4),
                    child: LinearProgressIndicator(value: progress, minHeight: 6),
                  ),
                if (below) ?button,
              ],
            ),
          ),
          if (!below) ?button,
          IconButton(tooltip: close, onPressed: onClose, icon: const Icon(Icons.close_rounded)),
        ],
      ),
    );
  }
}
