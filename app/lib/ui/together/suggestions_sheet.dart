import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/busy_button.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'arrivals.dart';
import 'meeting.dart';

/// Two or three good places with everybody's arrival time. One tap sets the pin.
class SuggestionsSheet extends StatefulWidget {
  const SuggestionsSheet({super.key, required this.me});

  final GeoPoint? me;

  @override
  State<SuggestionsSheet> createState() => _SuggestionsSheetState();
}

class _SuggestionsSheetState extends State<SuggestionsSheet> {
  Future<List<MeetSuggestion>>? _found;
  late GroupView _view;

  /// Members without a usable position, who are therefore not counted.
  late List<String> _missing;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_found != null) return;
    final services = context.services;
    final meeting = Meeting.of(services, widget.me);
    _view = services.group.view.value;
    _missing = [
      for (final m in _view.group?.members ?? const <Member>[])
        if (!meeting.includes(m.id)) m.id == _view.myId ? S.youObject : m.name,
    ];
    _found = meeting.suggestions();
  }

  Future<void> _set(MeetSuggestion s) async {
    try {
      await context.services.group.setMeet(s.place, s.label);
    } on GroupException catch (e) {
      if (mounted) setState(() => _error = S.groupError(e.code));
      return;
    }
    if (!mounted) return;
    Navigator.pop(context);
    showMessage(context, S.meetMoved);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _found,
    builder: (context, found) {
      final places = found.data;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(S.whereToMeet, text: places == null ? S.meetSearching : null),
          if (places == null && !found.hasError)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (places == null || places.isEmpty)
            Text(S.meetNone, style: Theme.of(context).textTheme.bodyLarge)
          else ...[
            for (final s in places) _Place(suggestion: s, view: _view, onPressed: () => _set(s)),
            const SizedBox(height: 4),
            ErrorNote(_error),
            if (_missing.isNotEmpty)
              Text(S.meetWithout(_missing), style: Theme.of(context).textTheme.bodySmall),
            Text(S.meetNote, style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      );
    },
  );
}

class _Place extends StatelessWidget {
  const _Place({required this.suggestion, required this.view, required this.onPressed});

  final MeetSuggestion suggestion;
  final GroupView view;
  final Future<void> Function() onPressed;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.colors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(suggestion.label, style: text.titleMedium)),
              const SizedBox(width: 12),
              BusyButton(label: S.meetHere, onPressed: onPressed),
            ],
          ),
          const SizedBox(height: 12),
          Arrivals(view: view, seconds: suggestion.arrivalSeconds),
        ],
      ),
    );
  }
}
