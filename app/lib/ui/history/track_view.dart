import 'package:material_ui/material_ui.dart';

import 'day_track.dart';
import 'fast_stretch.dart';
import 'replay.dart';
import 'session_map.dart';
import 'track_slider.dart';

/// The map of a day or a run with the slider under it, and [child] below. Both
/// stay where they are while the rest scrolls; the map can fill the page.
class TrackView extends StatefulWidget {
  const TrackView({
    super.key,
    required this.day,
    required this.cursor,
    required this.child,
    this.shown,
    this.stretch,
    this.onOpen,
  });

  final DayTrack day;
  final ValueNotifier<double> cursor;
  final Widget child;

  /// The run, lift or break to show; null for the whole day.
  final int? shown;

  /// The stretch of the day that is shown instead of all of it.
  final ValueNotifier<FastStretch?>? stretch;
  final void Function(int index)? onOpen;

  @override
  State<TrackView> createState() => _TrackViewState();
}

class _TrackViewState extends State<TrackView> with SingleTickerProviderStateMixin {
  final _large = ValueNotifier(false);

  /// "Back" leads to the day only when the page began with the day.
  late final _first = widget.stretch?.value;
  late final _replay = Replay(vsync: this, cursor: widget.cursor, plan: _plan());

  ReplayPlan _plan() => ReplayPlan(widget.day, only: widget.shown);

  @override
  void didUpdateWidget(TrackView old) {
    super.didUpdateWidget(old);
    if (old.day != widget.day || old.shown != widget.shown) _replay.plan = _plan();
  }

  @override
  void dispose() {
    _replay.dispose();
    _large.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_large, widget.stretch]),
    child: widget.child,
    builder: (context, child) {
      final large = _large.value, stretch = widget.stretch?.value;
      return PopScope(
        canPop: !large && (stretch == null || stretch == _first),
        onPopInvokedWithResult: (popped, _) {
          if (popped) return;
          large ? _large.value = false : widget.stretch?.value = null;
        },
        child: _content(large, child!),
      );
    },
  );

  Widget _content(bool large, Widget child) => Column(
    children: [
      Expanded(
        flex: 6,
        child: SessionMap(
          day: widget.day,
          cursor: widget.cursor,
          large: _large,
          replay: _replay,
          shown: widget.shown,
          stretch: widget.stretch,
        ),
      ),
      SafeArea(
        top: false,
        bottom: large,
        child: TrackSlider(
          day: widget.day,
          cursor: widget.cursor,
          replay: _replay,
          shown: widget.shown,
          onOpen: widget.onOpen,
        ),
      ),
      // Kept, so that it is still scrolled to the same place afterwards.
      Flexible(
        flex: large ? 0 : 4,
        fit: FlexFit.tight,
        child: SizedBox(height: large ? 0 : null, child: child),
      ),
    ],
  );
}
