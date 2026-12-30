import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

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
    final text = _text;
    if (text == null || uiNow().toLocal().hour < _liftsMayClose) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(text, style: Theme.of(context).textTheme.bodySmall),
    );
  }

  String? get _text {
    final view = this.view;
    if (view == null) return S.meetNeedsLiftYou;
    // Somebody may leave the group while this is on the screen.
    final who = [
      for (final m in view.group?.members ?? const <Member>[])
        if (ids.contains(m.id)) m,
    ];
    return switch (who) {
      [] => null,
      [final one] when one.id == view.myId => S.meetNeedsLiftYou,
      [final one] => S.meetNeedsLift(one.name),
      _ => S.meetNeedLift,
    };
  }
}
