import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'issues.dart';
import 'start_recording.dart';

/// Start, or Pause and Stop. The same large buttons on the map and in "My day".
class RecordControls extends StatelessWidget {
  const RecordControls({super.key, required this.issues, this.onStart});

  final RecordingIssues issues;

  /// Start was tapped; recording can also begin by itself.
  final VoidCallback? onStart;

  Future<void> _stop(BuildContext context) async {
    final recorder = context.services.recorder;
    final help = context.services.group.myHelp.value;
    final calling = help != null && !help.ended && !help.lost;
    final end = await confirm(
      context,
      title: S.stopTitle,
      text: !calling
          ? S.stopText
          : help.sentAt == null
          ? S.stopHelpNotSentText
          : S.stopHelpText,
      dangerous: calling,
      action: S.stopConfirm,
      keep: S.stopKeep,
    );
    if (end) await recorder.stop();
  }

  @override
  Widget build(BuildContext context) {
    final recorder = context.services.recorder;
    return ValueListenableBuilder(
      valueListenable: recorder.live,
      builder: (context, live, _) => switch (live.status) {
        RecorderStatus.idle => BigButton(
          icon: Icons.play_arrow_rounded,
          label: S.start,
          go: true,
          onPressed: () {
            onStart?.call();
            startRecording(context, issues);
          },
        ),
        final status => Row(
          children: [
            Expanded(
              flex: 3,
              child: status == RecorderStatus.paused
                  ? BigButton(
                      icon: Icons.play_arrow_rounded,
                      label: S.resume,
                      go: true,
                      onPressed: () => startRecording(context, issues),
                    )
                  : BigButton(icon: Icons.pause_rounded, label: S.pause, onPressed: recorder.pause),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: BigButton(
                icon: Icons.stop_rounded,
                label: S.stop,
                quiet: true,
                onPressed: () => _stop(context),
              ),
            ),
          ],
        ),
      },
    );
  }
}

/// A button for thick gloves.
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.go = false,
    this.quiet = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool go;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (fill, ink) = go
        ? (SkiColors.go, SkiColors.onGo)
        : quiet
        ? (c.surface, c.ink)
        : (c.ink, c.surface);
    final button = Material(
      color: fill,
      elevation: 3,
      shadowColor: Colors.black54,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: quiet ? BorderSide(color: c.soft, width: 1.5) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 66),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 32, color: ink),
                const SizedBox(width: 6),
                Flexible(
                  child: FittedBox(
                    child: Text(
                      label,
                      maxLines: 1,
                      style: Theme.of(context).textTheme.titleLarge!.copyWith(color: ink),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Otherwise a screen reader reads it as one with the texts around it.
    return Semantics(container: true, button: true, child: button);
  }
}
