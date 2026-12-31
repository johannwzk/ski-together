import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/busy_button.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import 'arrivals.dart';
import 'meet_title.dart';
import 'meeting.dart';
import 'my_place.dart';

/// The agreed place: who needs how long, and a way to take it back.
class MeetPointSheet extends StatefulWidget {
  const MeetPointSheet({super.key, required this.me, required this.actions});

  final GeoPoint? me;
  final Widget actions;

  @override
  State<MeetPointSheet> createState() => _MeetPointSheetState();
}

class _MeetPointSheetState extends State<MeetPointSheet> with MyPlace {
  Future<PlaceTimes>? _arrivals;
  late GroupView _view;
  String? _error;

  @override
  GeoPoint? get me => widget.me;

  @override
  void askAgain() => setState(_ask);

  void _ask() {
    _arrivals = mapComing
        ? null
        : Meeting.of(context.services, myPlace, foundAt: foundAt).arrivals(_view.group!.meet!.geo);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_arrivals != null) return;
    _view = context.services.group.view.value;
    _ask();
  }

  Future<void> _clear() async {
    try {
      await context.services.group.clearMeet();
      if (mounted) Navigator.pop(context);
    } on GroupException catch (e) {
      if (mounted) setState(() => _error = S.groupError(e.code));
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHeader(meetTitle(_view.group!.meet!.label), text: S.meetTimes),
      PlaceArrivals(view: _view, times: _arrivals),
      if (!(_view.me?.away ?? false)) myAge(context),
      const SizedBox(height: 22),
      ErrorNote(_error),
      widget.actions,
      const SizedBox(height: 12),
      OutlinedButton(onPressed: _clear, child: Text(S.meetClear)),
    ],
  );
}
