import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/busy_button.dart';
import '../strings.dart';
import 'set_meet.dart';

/// "Meet here" for a place that is shown in a sheet.
class MeetButton extends StatefulWidget {
  const MeetButton({super.key, required this.at, required this.label, this.quiet = false});

  final GeoPoint at;
  final String Function() label;

  /// Next to something larger.
  final bool quiet;

  @override
  State<MeetButton> createState() => _MeetButtonState();
}

class _MeetButtonState extends State<MeetButton> {
  String? _error;

  Future<void> _set() async {
    final error = await setMeet(context, widget.at, widget.label());
    if (mounted) setState(() => _error = error);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ErrorNote(_error),
      BusyButton(label: S.meetHere, onPressed: _set, quiet: widget.quiet),
    ],
  );
}
