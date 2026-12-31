import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/sheets.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import 'arrivals.dart';
import 'meet_button.dart';
import 'meet_title.dart';
import 'meeting.dart';
import 'my_place.dart';

/// After a long press on the map: name the place and set it for everybody.
class MeetHereSheet extends StatefulWidget {
  const MeetHereSheet({super.key, required this.at, required this.me});

  final GeoPoint at;
  final GeoPoint? me;

  @override
  State<MeetHereSheet> createState() => _MeetHereSheetState();
}

class _MeetHereSheetState extends State<MeetHereSheet> with MyPlace {
  final _name = TextEditingController();
  String? _suggested;
  Future<PlaceTimes>? _arrivals;

  @override
  GeoPoint? get me => widget.me;

  @override
  void askAgain() => setState(() {
    if (_name.text == meetTitle(_suggested!)) _suggestName();
    _ask();
  });

  void _ask() {
    _arrivals = mapComing
        ? null
        : Meeting.of(context.services, myPlace, foundAt: foundAt).arrivals(widget.at);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_suggested != null) return;
    _suggestName();
    _ask();
  }

  void _suggestName() {
    final suggested =
        placeName(
          context.services.mapData.view.value.map,
          widget.at,
          (piste) => pisteTitle(piste, texts: sentTexts),
          top: sentTexts.liftTop,
          bottom: sentTexts.liftBottom,
        ) ??
        sentTexts.meetPoint;
    _suggested = suggested;
    _name.text = meetTitle(suggested);
  }

  /// What others get, see [meetTitle].
  String get _label => switch (_name.text.trim()) {
    '' => sentTexts.meetPoint,
    final name => name == meetTitle(_suggested!) ? _suggested! : name,
  };

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHeader(S.meetHereTitle),
      TextField(
        controller: _name,
        maxLength: 60,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: S.meetOwnName, counterText: ''),
      ),
      const SizedBox(height: 18),
      PlaceArrivals(view: context.services.group.view.value, times: _arrivals),
      if (!(context.services.group.view.value.me?.away ?? false)) myAge(context),
      const SizedBox(height: 20),
      MeetButton(at: widget.at, label: () => _label),
    ],
  );
}
