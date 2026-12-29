import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../recording/issues.dart';
import '../recording/record_controls.dart';
import '../services.dart';
import '../theme/colors.dart';
import 'group_panel.dart';
import 'no_group_panel.dart';

const panelMiddle = 0.55;

/// Share of the height that keeps the buttons and the first line in view.
double panelMin(BuildContext context) {
  final height = MediaQuery.sizeOf(context).height;
  return (182 / height).clamp(0.2, 0.45);
}

/// Pulled up from the bottom of the map. The recording buttons stay on top of
/// it, wherever it is.
class TogetherPanel extends StatelessWidget {
  const TogetherPanel({
    super.key,
    required this.controller,
    required this.issues,
    required this.me,
    required this.onShow,
    required this.onMeet,
  });

  final DraggableScrollableController controller;
  final RecordingIssues issues;
  final GeoPoint? me;
  final void Function(GeoPoint at) onShow;
  final VoidCallback onMeet;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final view = context.services.group.view.value;
    return DraggableScrollableSheet(
      controller: controller,
      initialChildSize: panelMin(context),
      minChildSize: panelMin(context),
      maxChildSize: 0.88,
      snap: true,
      snapSizes: const [panelMiddle],
      builder: (context, scroll) => Material(
        color: c.surface,
        elevation: 8,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        clipBehavior: Clip.antiAlias,
        child: CustomScrollView(
          controller: scroll,
          slivers: [
            PinnedHeaderSliver(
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
                      child: RecordControls(issues: issues),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: view.inGroup
                  ? GroupPanel(view: view, me: me, onShow: onShow, onMeet: onMeet)
                  : NoGroupPanel(issues: issues, lostGroup: view.lostGroup),
            ),
          ],
        ),
      ),
    );
  }
}
