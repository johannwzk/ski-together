import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/height_reporter.dart';
import '../recording/issues.dart';
import '../recording/record_controls.dart';
import '../services.dart';
import '../theme/colors.dart';
import 'friend_help_panel.dart';
import 'friend_panel.dart';
import 'friend_status.dart';
import 'group_panel.dart';
import 'in_need.dart';
import 'no_group_panel.dart';

const _panelMax = 0.88;

/// Pulled up from the bottom of the map, with three places to stop at. All the way down only
/// the recording buttons are left, and whoever needs help. In the middle it is just as high as
/// what matters most: the group and the first friends, never cut through. Pulled up it ends
/// with its content, so that the map stays in sight.
class TogetherPanel extends StatefulWidget {
  const TogetherPanel({
    super.key,
    required this.controller,
    required this.low,
    required this.middle,
    required this.rest,
    required this.onHeights,
    required this.onRaise,
    required this.issues,
    required this.onStart,
    required this.me,
    required this.followed,
    required this.onFollow,
    required this.onMeet,
  });

  final DraggableScrollableController controller;

  /// The shares of the height at its two lower stops.
  final double low, middle;

  /// The one of them where it is without a finger.
  final double rest;

  /// How high it should be at these stops.
  final void Function(double low, double middle) onHeights;

  /// The handle was tapped with the panel all the way down.
  final VoidCallback onRaise;
  final RecordingIssues issues;
  final VoidCallback onStart;
  final GeoPoint? me;

  /// The friend being watched, who then has the panel to themself.
  final Member? followed;

  final void Function(String? id) onFollow;
  final VoidCallback onMeet;

  @override
  State<TogetherPanel> createState() => _TogetherPanelState();
}

class _TogetherPanelState extends State<TogetherPanel> {
  double _buttons = 0;
  double _inNeed = 0;
  double _first = 0;
  double _content = 0;

  /// The heights that the map has made room for.
  double _toldLow = 0, _toldMiddle = 0;

  ScrollController? _scroll;

  /// Where the panel stops between its ends. Always the same list: with a new one the sheet
  /// goes to the nearest stop, even out of the hand or the swipe that is moving it.
  final _stops = <double>[];

  /// Somebody else in the panel is read from the top, and so it makes way for the map.
  /// Just as what comes back after the map had it all for itself.
  @override
  void didUpdateWidget(TogetherPanel old) {
    super.didUpdateWidget(old);
    final other = old.followed?.id != widget.followed?.id;
    final wentDown = old.rest != old.low && widget.rest == widget.low;
    if (!other && !wentDown) return;
    // Until it is measured it may go all the way up, for a finger that is already moving it.
    if (other) _content = 0;
    // Not by a jump, which would end a swipe.
    final scroll = _scroll;
    if (scroll != null && scroll.hasClients && scroll.offset != 0) scroll.position.correctPixels(0);
  }

  void _measured({double? buttons, double? inNeed, double? first}) {
    _buttons = buttons ?? _buttons;
    _inNeed = inNeed ?? _inNeed;
    _first = first ?? _first;
    if (_buttons == 0 || _first == 0) return;
    // A friend's text that wraps now and then must not move the buttons on the map each time.
    final line = MediaQuery.textScalerOf(context).scale(24);
    double room(double height, double told) =>
        height < told && told - height < line ? told : height;
    final low = room(_buttons + _inNeed, _toldLow);
    final middle = room(_buttons + _inNeed + _first, _toldMiddle);
    if (low == _toldLow && middle == _toldMiddle) return;
    widget.onHeights(_toldLow = low, _toldMiddle = middle);
  }

  void _firstMeasured(double height) => _measured(first: height);

  /// Share of [height] at which everything in the panel can be seen.
  double _full(double height) =>
      _content == 0 ? _panelMax : ((_buttons + _content) / height).clamp(widget.middle, _panelMax);

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, box) => _sheet(context, _full(box.maxHeight)));

  Widget _sheet(BuildContext context, double full) {
    final c = context.colors;
    final view = context.services.group.view.value;
    return DraggableScrollableSheet(
      controller: widget.controller,
      initialChildSize: widget.rest,
      minChildSize: widget.low,
      maxChildSize: full,
      snap: true,
      snapSizes: _stops
        ..clear()
        ..add(widget.middle),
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
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          excludeFromSemantics: true,
                          onTap: widget.rest == widget.low ? widget.onRaise : null,
                          child: Center(
                            child: Container(
                              width: 44,
                              height: 5,
                              margin: const EdgeInsets.symmetric(vertical: 9),
                              decoration: BoxDecoration(
                                color: c.soft,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      HeightReporter(
                        onHeight: (height) => _measured(inNeed: height),
                        child: InNeed(
                          members: [
                            for (final m in view.others)
                              if (isInNeed(m, view.group) && m.id != widget.followed?.id) m,
                          ],
                          me: widget.me,
                          onFollow: widget.onFollow,
                        ),
                      ),
                      _panel(view),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _panel(GroupView view) => switch (widget.followed) {
    final followed? when followed.help != null => FriendHelpPanel(
      key: ValueKey(followed.id),
      member: followed,
      me: widget.me,
      admin: view.me?.admin ?? false,
      onBack: () => widget.onFollow(null),
      onFirstHeight: _firstMeasured,
    ),
    final followed? => FriendPanel(
      key: ValueKey(followed.id),
      member: followed,
      me: widget.me,
      admin: view.me?.admin ?? false,
      onBack: () => widget.onFollow(null),
      onFirstHeight: _firstMeasured,
    ),
    _ when view.inGroup => GroupPanel(
      view: view,
      me: widget.me,
      onFollow: widget.onFollow,
      onMeet: widget.onMeet,
      onFirstHeight: _firstMeasured,
    ),
    _ => NoGroupPanel(
      issues: widget.issues,
      lostGroup: view.lostGroup,
      lostGroupOver: view.lostGroupOver,
      onFirstHeight: _firstMeasured,
    ),
  };
}
