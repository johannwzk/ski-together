import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/height_reporter.dart';
import '../recording/issues.dart';
import '../recording/record_controls.dart';
import '../services.dart';
import '../theme/colors.dart';
import 'friend_help_panel.dart';
import 'friend_panel.dart';
import 'group_panel.dart';
import 'no_group_panel.dart';

const panelMiddle = 0.55;
const _panelMax = 0.88;

/// Pulled up from the bottom of the map. The recording buttons stay on top of
/// it, wherever it is. At rest it is just as high as what matters most: the
/// buttons, the group and the first friends, never cut through the middle.
/// Pulled up it ends with its content, so that the map stays in sight.
class TogetherPanel extends StatefulWidget {
  const TogetherPanel({
    super.key,
    required this.controller,
    required this.rest,
    required this.onRestHeight,
    required this.issues,
    required this.onStart,
    required this.me,
    required this.followed,
    required this.aside,
    required this.onFollow,
    required this.onMeet,
  });

  final DraggableScrollableController controller;

  /// Share of the height it takes at rest.
  final double rest;

  /// How high it should be at rest.
  final ValueChanged<double> onRestHeight;
  final RecordingIssues issues;
  final VoidCallback onStart;
  final GeoPoint? me;

  /// The friend being watched, who then has the panel to themself.
  final Member? followed;

  /// The map is being tapped on. At rest the panel then leaves it all but the buttons.
  final bool aside;
  final void Function(String? id) onFollow;
  final VoidCallback onMeet;

  @override
  State<TogetherPanel> createState() => _TogetherPanelState();
}

class _TogetherPanelState extends State<TogetherPanel> {
  double _buttons = 0;
  double _first = 0;
  double _content = 0;

  /// The height at rest that the map has made room for.
  double _told = 0;

  ScrollController? _scroll;
  bool _touched = false;
  (double rest, double full)? _ends;
  List<double> _stops = [];

  /// Where the panel stops on its way to [full]. A new list makes the sheet go
  /// to the nearest stop, even out of the hand that is dragging it. So the list
  /// only changes with the ends, and under a finger just its content does.
  List<double> _stopsTo(double full) {
    final ends = (widget.rest, full);
    if (ends == _ends) return _stops;
    _ends = ends;
    // Not a second stop right beside the first or the last one.
    final stops = [if (panelMiddle - widget.rest > 0.1 && full - panelMiddle > 0.1) panelMiddle];
    if (!_touched) return _stops = stops;
    return _stops
      ..clear()
      ..addAll(stops);
  }

  /// Somebody else in the panel is read from the top, and so it makes way for the map.
  @override
  void didUpdateWidget(TogetherPanel old) {
    super.didUpdateWidget(old);
    if (old.followed?.id == widget.followed?.id && old.aside == widget.aside) return;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (old.aside != widget.aside) _measured();
      final scroll = _scroll;
      if (scroll == null || !scroll.hasClients) return;
      // A jump also ends a swipe, so only if there is something to jump over.
      if (scroll.offset != 0) scroll.jumpTo(0);
    });
  }

  void _measured({double? buttons, double? first}) {
    _buttons = buttons ?? _buttons;
    _first = first ?? _first;
    if (_buttons == 0 || _first == 0) return;
    final height = widget.aside ? _buttons : _buttons + _first;
    // A friend's text that wraps now and then must not move the buttons on the map each time.
    final line = MediaQuery.textScalerOf(context).scale(24);
    if (height < _told && _told - height < line) return;
    widget.onRestHeight(_told = height);
  }

  void _firstMeasured(double height) => _measured(first: height);

  /// Share of [height] at which everything in the panel can be seen.
  double _full(double height) =>
      _content == 0 ? _panelMax : ((_buttons + _content) / height).clamp(widget.rest, _panelMax);

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _touched = true,
    onPointerUp: (_) => _touched = false,
    onPointerCancel: (_) => _touched = false,
    child: LayoutBuilder(builder: (context, box) => _sheet(context, _full(box.maxHeight))),
  );

  Widget _sheet(BuildContext context, double full) {
    final c = context.colors;
    final view = context.services.group.view.value;
    return DraggableScrollableSheet(
      controller: widget.controller,
      initialChildSize: widget.rest,
      minChildSize: widget.rest,
      maxChildSize: full,
      snap: true,
      snapSizes: _stopsTo(full),
      builder: (context, scroll) {
        _scroll = scroll;
        return Material(
          color: c.surface,
          elevation: 8,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          clipBehavior: Clip.antiAlias,
          child: CustomScrollView(
            controller: scroll,
            slivers: [
              PinnedHeaderSliver(
                child: HeightReporter(
                  onHeight: (height) => _measured(buttons: height),
                  child: ColoredBox(
                    color: c.surface,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 44,
                          height: 5,
                          margin: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color: c.soft,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: RecordControls(issues: widget.issues, onStart: widget.onStart),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: HeightReporter(
                  onHeight: (height) => setState(() => _content = height),
                  child: widget.followed?.help != null
                      ? FriendHelpPanel(
                          key: ValueKey(widget.followed!.id),
                          member: widget.followed!,
                          me: widget.me,
                          admin: view.me?.admin ?? false,
                          onBack: () => widget.onFollow(null),
                          onFirstHeight: _firstMeasured,
                        )
                      : widget.followed != null
                      ? FriendPanel(
                          key: ValueKey(widget.followed!.id),
                          member: widget.followed!,
                          me: widget.me,
                          admin: view.me?.admin ?? false,
                          onBack: () => widget.onFollow(null),
                          onFirstHeight: _firstMeasured,
                        )
                      : view.inGroup
                      ? GroupPanel(
                          view: view,
                          me: widget.me,
                          onFollow: widget.onFollow,
                          onMeet: widget.onMeet,
                          onFirstHeight: _firstMeasured,
                        )
                      : NoGroupPanel(
                          issues: widget.issues,
                          lostGroup: view.lostGroup,
                          lostGroupOver: view.lostGroupOver,
                          onFirstHeight: _firstMeasured,
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
