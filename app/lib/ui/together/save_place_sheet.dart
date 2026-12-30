import 'package:material_ui/material_ui.dart';

import '../common/labeled.dart';
import '../common/sheets.dart';
import '../route/route_strings.dart';
import 'meet_title.dart';

/// Asks what a place shall be called, and closes with that. Without an answer it
/// is what the app has [suggested], see [meetTitle].
class SavePlaceSheet extends StatefulWidget {
  const SavePlaceSheet({super.key, required this.suggested});

  final String suggested;

  @override
  State<SavePlaceSheet> createState() => _SavePlaceSheetState();
}

class _SavePlaceSheetState extends State<SavePlaceSheet> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final typed = _name.text.trim();
    Navigator.pop(context, typed.isEmpty ? widget.suggested : typed);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHeader(RouteS.savePlaceTitle),
      Labeled(
        RouteS.name,
        child: TextField(
          controller: _name,
          autofocus: true,
          maxLength: 40,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _save(),
          decoration: InputDecoration(hintText: meetTitle(widget.suggested), counterText: ''),
        ),
      ),
      const SizedBox(height: 22),
      FilledButton(onPressed: _save, child: Text(RouteS.save)),
    ],
  );
}
