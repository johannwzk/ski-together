import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/busy_button.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../settings/about_page.dart';
import '../strings.dart';

/// Loads the piste map of the area looked at from the resort's website, or tells about the one
/// that is there. Closes with true once a new one can be shown.
class PisteMapSheet extends StatefulWidget {
  const PisteMapSheet({super.key});

  static Future<bool> open(BuildContext context) async =>
      await showSkiSheet<bool>(context, (_) => const PisteMapSheet()) ?? false;

  @override
  State<PisteMapSheet> createState() => _PisteMapSheetState();
}

class _PisteMapSheetState extends State<PisteMapSheet> {
  late final PisteMapController _maps;
  late final PisteMapPicture? _before;
  late final Panorama? _of;
  bool _ready = false;

  /// Something is being loaded, or was while this was open.
  bool _loaded = false;
  bool _closed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_ready) return;
    _ready = true;
    _maps = context.services.pisteMaps;
    _before = _maps.view.value.picture;
    _of = _maps.view.value.here;
    _loaded = _maps.view.value.progress != null;
    _maps.view.addListener(_onMaps);
  }

  @override
  void dispose() {
    _maps.view.removeListener(_onMaps);
    super.dispose();
  }

  void _onMaps() {
    final PisteMapView(:here, :picture, :progress) = _maps.view.value;
    if (here?.id != _of?.id) return _close(false);
    if (progress != null) {
      _loaded = true;
    } else if (_loaded && picture != null && !identical(picture, _before)) {
      _close(true);
    }
  }

  void _close(bool loaded) {
    if (_closed || !mounted) return;
    _closed = true;
    // Whatever was opened on top of the sheet stays.
    final route = ModalRoute.of(context)!;
    if (route.isCurrent) {
      Navigator.pop(context, loaded);
    } else if (route.isActive) {
      Navigator.of(context).removeRoute(route, loaded);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _maps.view,
    builder: (context, view, _) {
      final map = view.here ?? _of;
      if (map?.source case final source?) return _content(context, view, map!, source);
      return const SizedBox.shrink();
    },
  );

  Widget _content(BuildContext context, PisteMapView view, Panorama map, PanoramaSource source) {
    final small = Theme.of(context).textTheme.bodySmall;
    final load = view.picture == null || view.newer || view.picture!.panorama == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        SheetHeader(
          S.pisteMapOf(map.name),
          text: switch (view.picture) {
            null => S.pisteMapText(_host(source.file), (source.bytes / 1e6).round()),
            PisteMapPicture(panorama: null) => S.pisteMapNew,
            _ => S.pisteMapRough,
          },
        ),
        if (view.progress case final progress?) ...[
          Text(view.preparing ? S.pisteMapPreparing : S.pisteMapLoading),
          LinearProgressIndicator(value: progress, minHeight: 8),
          OutlinedButton(onPressed: _maps.cancel, child: Text(S.cancel)),
        ] else ...[
          if (view.problem case final problem?) ErrorNote(_reason(problem)),
          if (load)
            FilledButton(
              onPressed: () => unawaited(_maps.load()),
              child: Text(switch (view) {
                PisteMapView(problem: _?) => S.tryAgain,
                PisteMapView(picture: _?) => S.refresh,
                _ => S.pisteMapLoad,
              }),
            ),
          if (view.picture != null || view.problem == PisteMapProblem.moved)
            OutlinedButton(
              onPressed: () => openLink(context, '${source.page}'),
              child: Text(S.pisteMapPage),
            ),
          if (view.picture != null)
            OutlinedButton(
              onPressed: () {
                _close(false);
                unawaited(_maps.remove());
              },
              child: Text(S.remove),
            ),
        ],
        Text(
          [S.pisteMapCredits(source.owner), if (view.picture != null) ?map.season].join(' · '),
          style: small,
        ),
      ],
    );
  }

  static String _host(Uri url) => url.host.replaceFirst('www.', '');

  static String _reason(PisteMapProblem problem) => switch (problem) {
    PisteMapProblem.offline => S.offlineFailedText,
    PisteMapProblem.moved => S.pisteMapMoved,
    PisteMapProblem.storageFull => S.offlineFullText,
    PisteMapProblem.unreadable => S.pisteMapUnreadable,
  };
}
