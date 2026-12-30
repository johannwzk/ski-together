import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:ski_core/ski_core.dart';

import '../../../app_api.dart';
import '../../common/busy_button.dart';
import '../../common/sheets.dart';
import '../../services.dart';
import '../../strings.dart';
import 'recap_picture.dart';

/// Shows the picture of a day, to be sent to friends, or the track as a file.
Future<void> shareDay(BuildContext context, SessionDetail day) =>
    showSkiSheet<void>(context, (_) => _ShareDay(day: day));

class _ShareDay extends StatefulWidget {
  const _ShareDay({required this.day});

  final SessionDetail day;

  @override
  State<_ShareDay> createState() => _ShareDayState();
}

class _ShareDayState extends State<_ShareDay> {
  SkiMap? _map;
  late SkiLines _lines;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Not where the recording began: that may be at home.
    final lift = widget.day.segments.where((s) => s.kind != SegmentKind.rest).firstOrNull;
    if (lift != null) {
      context.services.mapData.ensureAround(widget.day.points[lift.startIndex].geo);
    }
  }

  Future<void> _send(Future<void> Function() send) async {
    setState(() => _error = null);
    try {
      await send();
      if (mounted) Navigator.pop(context);
    } on Exception {
      if (mounted) setState(() => _error = S.shareFailed);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: context.services.mapData.view,
    builder: (context, view, _) {
      if (!identical(_map, view.map)) {
        _map = view.map;
        _lines = skiLines(widget.day, view.map);
      }
      final summary = widget.day.summary;
      final picture = _lines.runs.isEmpty
          ? null
          : RecapPicture(
              day: summary,
              map: view.map,
              lines: _lines,
              fmt: context.fmt,
              simple: context.simple,
            );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(S.shareDay),
          if (picture != null) ...[
            Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth:
                      MediaQuery.sizeOf(context).height * 0.52 * RecapPicture.size.aspectRatio,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: AspectRatio(
                    aspectRatio: RecapPicture.size.aspectRatio,
                    child: RepaintBoundary(child: CustomPaint(painter: picture)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 18),
          ],
          ErrorNote(_error),
          if (picture != null) ...[
            BusyButton(
              label: S.sharePicture,
              onPressed: () => _send(() async {
                final file = XFile.fromData(await picture.png(), mimeType: 'image/png');
                await SharePlus.instance.share(
                  ShareParams(files: [file], fileNameOverrides: ['ski-together.png']),
                );
              }),
            ),
            const SizedBox(height: 10),
          ],
          BusyButton(
            label: S.share,
            quiet: picture != null,
            onPressed: () => _send(() => context.services.sessions.shareGpx(summary.id)),
          ),
        ],
      );
    },
  );
}
