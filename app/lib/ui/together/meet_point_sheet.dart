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

/// The agreed place: who needs how long, and a way to take it back.
class MeetPointSheet extends StatefulWidget {
  const MeetPointSheet({super.key, required this.me});

  final GeoPoint? me;

  @override
  State<MeetPointSheet> createState() => _MeetPointSheetState();
}

class _MeetPointSheetState extends State<MeetPointSheet> {
  Future<Map<String, double?>>? _arrivals;
  late GroupView _view;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_arrivals != null) return;
    final services = context.services;
    _view = services.group.view.value;
    _arrivals = Meeting.of(services, widget.me).arrivals(_view.group!.meet!.geo);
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
      FutureBuilder(
        future: _arrivals,
        builder: (context, times) => times.hasData
            ? Arrivals(view: _view, seconds: times.data!)
            : const SizedBox(height: 40),
      ),
      const SizedBox(height: 22),
      ErrorNote(_error),
      FilledButton(onPressed: () => Navigator.pop(context), child: Text(S.close)),
      const SizedBox(height: 10),
      OutlinedButton(onPressed: _clear, child: Text(S.meetClear)),
    ],
  );
}
