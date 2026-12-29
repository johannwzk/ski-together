import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/busy_button.dart';
import '../common/sheets.dart';
import '../services.dart';
import '../strings.dart';
import 'meeting.dart';
import 'suggested_place.dart';

/// Two or three good places with everybody's arrival time. One tap sets the pin.
class SuggestionsSheet extends StatefulWidget {
  const SuggestionsSheet({super.key, required this.me});

  final GeoPoint? me;

  @override
  State<SuggestionsSheet> createState() => _SuggestionsSheetState();
}

class _SuggestionsSheetState extends State<SuggestionsSheet> {
  /// Everybody with a usable position, also who sits out.
  late Meeting _everybody;
  late GroupView _view;

  /// Who counts in this search. Only here: nothing changes for the group.
  late Set<String> _coming;
  Future<List<MeetSuggestion>>? _found;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_found != null) return;
    final services = context.services;
    _view = services.group.view.value;
    _everybody = Meeting.of(services, widget.me, withAway: true);
    _coming = {
      for (final m in _members)
        if (_everybody.includes(m.id) && !m.away) m.id,
    };
    _found = _everybody.only(_coming).suggestions();
  }

  List<Member> get _members => _view.group?.members ?? const [];

  /// People who should count, but whose position is not known.
  List<String> get _missing => [
    for (final m in _members)
      if (!_everybody.includes(m.id) && !m.away && !m.follower)
        m.id == _view.myId ? S.youObject : m.name,
  ];

  void _toggle(Member m, bool coming) => setState(() {
    coming ? _coming.add(m.id) : _coming.remove(m.id);
    _found = _everybody.only(_coming).suggestions();
  });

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
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SheetHeader(S.whereToMeet),
      Semantics(
        label: S.meetWho,
        child: Wrap(
          spacing: 8,
          children: [
            for (final m in _members)
              if (_everybody.includes(m.id))
                FilterChip(
                  label: Text(m.id == _view.myId ? S.you : m.name),
                  selected: _coming.contains(m.id),
                  onSelected: (coming) => _toggle(m, coming),
                ),
          ],
        ),
      ),
      if (_missing.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(S.meetWithout(_missing), style: Theme.of(context).textTheme.bodySmall),
        ),
      const SizedBox(height: 12),
      if (_coming.length < 2)
        Text(S.meetTooFew, style: Theme.of(context).textTheme.bodyLarge)
      else
        FutureBuilder(future: _found, builder: _places),
    ],
  );

  Widget _places(BuildContext context, AsyncSnapshot<List<MeetSuggestion>> found) {
    final text = Theme.of(context).textTheme;
    if (found.connectionState != ConnectionState.done) {
      return Padding(
        padding: const EdgeInsets.all(28),
        child: Center(
          child: Semantics(label: S.meetSearching, child: const CircularProgressIndicator()),
        ),
      );
    }
    final places = found.data ?? const [];
    if (places.isEmpty) return Text(S.meetNone, style: text.bodyLarge);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, s) in places.indexed)
          SuggestedPlace(suggestion: s, view: _view, best: i == 0, onPressed: () => _set(s)),
        const SizedBox(height: 4),
        ErrorNote(_error),
        Text(S.meetNote, style: text.bodySmall),
      ],
    );
  }
}
