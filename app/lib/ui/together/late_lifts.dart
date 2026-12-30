import 'package:material_ui/material_ui.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../strings.dart';

/// Hour of the day. The map knows no closing times; many lifts stop at about four.
const _liftsMayClose = 15;

/// Late in the day: who needs a lift that may already be closed. Else nothing.
class LateLifts extends StatelessWidget {
  const LateLifts({super.key, required GroupView this.view, required this.ids});

  /// For a way that only I go, and that takes a lift.
  const LateLifts.mine({super.key}) : view = null, ids = const {};

  final GroupView? view;
  final Set<String> ids;

  @override
  Widget build(BuildContext context) {
    if (view != null && ids.isEmpty || uiNow().toLocal().hour < _liftsMayClose) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(_text, style: Theme.of(context).textTheme.bodySmall),
    );
  }

  String get _text {
    final view = this.view;
    if (view == null) return S.meetNeedsLiftYou;
    if (ids.length > 1) return S.meetNeedLift;
    if (ids.single == view.myId) return S.meetNeedsLiftYou;
    return S.meetNeedsLift(view.group!.members.firstWhere((m) => m.id == ids.single).name);
  }
}
