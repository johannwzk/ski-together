import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/sheets.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import 'arrivals.dart';
import 'meet_button.dart';
import 'meeting.dart';

/// After a long press on the map: name the place and set it for everybody.
class MeetHereSheet extends StatefulWidget {
  const MeetHereSheet({super.key, required this.at, required this.me});

  final GeoPoint at;
  final GeoPoint? me;

  @override
  State<MeetHereSheet> createState() => _MeetHereSheetState();
}

class _MeetHereSheetState extends State<MeetHereSheet> {
  final _name = TextEditingController();
  Future<Map<String, double?>>? _arrivals;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_arrivals != null) return;
    final services = context.services;
    _name.text =
        placeName(
          services.mapData.view.value.map,
          widget.at,
          pisteTitle,
          top: S.liftTop,
          bottom: S.liftBottom,
        ) ??
        S.meetOwnDefault;
    _arrivals = Meeting.of(services, widget.me).arrivals(widget.at);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SheetHeader(S.meetHereTitle),
      TextField(
        controller: _name,
        maxLength: 60,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(hintText: S.meetOwnName, counterText: ''),
      ),
      const SizedBox(height: 18),
      FutureBuilder(
        future: _arrivals,
        builder: (context, times) => times.hasData
            ? Arrivals(view: context.services.group.view.value, seconds: times.data!)
            : const SizedBox(height: 40),
      ),
      const SizedBox(height: 20),
      MeetButton(
        at: widget.at,
        label: () => _name.text.trim().isEmpty ? S.meetOwnDefault : _name.text.trim(),
      ),
    ],
  );
}
