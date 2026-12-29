import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'issue_banner.dart';
import 'issues.dart';

/// What somebody has to know about the recording at a glance, above the
/// contents of both live tabs.
class RecordingNotes extends StatelessWidget {
  const RecordingNotes({super.key, required this.issues, required this.live});

  final RecordingIssues issues;
  final LiveSnapshot live;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (live.saveFailed) const _SaveFailed(),
      IssueBanner(issues: issues, live: live),
    ],
  );
}

/// Yellow like the button that ends it, so that nobody skis on for an hour
/// after a tap by accident.
class PausedBand extends StatelessWidget {
  const PausedBand({super.key, required this.live});

  final LiveSnapshot live;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final since = live.last?.time;
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: SkiColors.go,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 20, 14),
            child: Row(
              children: [
                const Icon(Icons.pause_rounded, size: 48, color: SkiColors.onGo),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        since == null ? S.paused : S.pausedSince(context.fmt.time(since)),
                        style: text.headlineSmall!.copyWith(color: SkiColors.onGo),
                      ),
                      Text(S.pausedText, style: text.bodyLarge!.copyWith(color: SkiColors.onGo)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SaveFailed extends StatelessWidget {
  const _SaveFailed();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      liveRegion: true,
      child: Container(
        color: scheme.error,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, size: 32, color: scheme.onError),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(S.saveFailed, style: text.titleSmall!.copyWith(color: scheme.onError)),
                  Text(S.saveFailedText, style: text.bodySmall!.copyWith(color: scheme.onError)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
