import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/busy_button.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';

/// Makes a place the meeting point for all and closes its sheet.
class MeetButton extends StatefulWidget {
  const MeetButton({super.key, required this.at, required this.label});

  final GeoPoint at;
  final String Function() label;

  @override
  State<MeetButton> createState() => _MeetButtonState();
}

class _MeetButtonState extends State<MeetButton> {
  String? _error;

  Future<void> _set() async {
    try {
      await context.services.group.setMeet(widget.at, widget.label());
    } on GroupException catch (e) {
      if (mounted) setState(() => _error = S.groupError(e.code));
      return;
    }
    if (!mounted) return;
    Navigator.pop(context);
    showMessage(context, S.meetMoved);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ErrorNote(_error),
      BusyButton(label: S.meetHere, onPressed: _set),
    ],
  );
}
