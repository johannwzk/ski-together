import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../common/busy_button.dart';
import '../common/sheets.dart';
import '../format.dart';
import '../services.dart';
import '../settings/choice.dart';
import '../settings/hardest_piste.dart';
import '../strings.dart';
import 'layers_sheet.dart';
import 'meeting.dart';
import 'my_place.dart';
import 'set_meet.dart';
import 'suggested_place.dart';

/// Two or three good places with everybody's arrival time. One tap sets the pin.
class SuggestionsSheet extends StatefulWidget {
  const SuggestionsSheet({super.key, required this.me});

  final GeoPoint? me;

  @override
  State<SuggestionsSheet> createState() => _SuggestionsSheetState();
}

class _SuggestionsSheetState extends State<SuggestionsSheet> with MyPlace {
  /// Everybody with a usable position, also who sits out.
  late Meeting _everybody;
  late GroupView _view;

  /// Who counts in this search. Only here: nothing changes for the group.
  late Set<String> _coming;

  /// Only places with something to eat or drink.
  var _huts = false;
  Future<List<MeetSuggestion>>? _found;

  var _asked = false;

  /// Counts what I asked for: another question clears the places of the one before.
  var _question = 0;
  String? _error;

  @override
  GeoPoint? get me => widget.me;

  /// The same question with a better answer: the places stay until the better ones are there.
  @override
  void askAgain() => setState(() {
    _locateAll();
    _find();
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_asked) return;
    _asked = true;
    _view = context.services.group.view.value;
    _locateAll();
    _coming = {
      for (final m in _members)
        if (_everybody.includes(m.id) && !m.away) m.id,
    };
    _search();
  }

  void _locateAll() =>
      _everybody = Meeting.of(context.services, myPlace, withAway: true, foundAt: foundAt);

  void _search() {
    _question++;
    _find();
  }

  void _find() => _found = mapComing ? null : _everybody.only(_coming).suggestions(huts: _huts);

  List<Member> get _members => _view.group?.members ?? const [];

  /// People who should count, but whose position is not known.
  List<String> get _missing => [
    for (final m in _members)
      if (!_everybody.includes(m.id) && !m.away && !m.follower)
        m.id == _view.myId ? S.youObject : shortName(m.name),
  ];

  void _toggle(Member m, bool coming) => setState(() {
    coming ? _coming.add(m.id) : _coming.remove(m.id);
    _search();
  });

  void _toEat(bool huts) => setState(() {
    _huts = huts;
    _search();
  });

  Future<void> _set(MeetSuggestion s) async {
    final error = await setMeet(context, s.place, s.label);
    if (mounted) setState(() => _error = error);
  }

  Future<void> _changeHardest() async {
    final services = context.services;
    final before = services.settings.settings.value.maxDifficulty;
    await showSkiSheet<void>(context, (_) => const HardestPisteSheet());
    if (!mounted || services.settings.settings.value.maxDifficulty == before) return;
    setState(() {
      _locateAll();
      _search();
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SheetHeader(S.whereToMeet),
      Semantics(
        label: S.meetWho,
        child: Wrap(
          spacing: 8,
          children: [
            for (final m in _members)
              if (_everybody.includes(m.id))
                FilterChip(
                  label: Text(m.id == _view.myId ? S.you : shortName(m.name)),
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
      if (_coming.contains(_view.myId)) myAge(context),
      // Above the places, where it is seen: it decides which ones are found.
      if (_coming.contains(_view.myId)) _YouSki(onTap: _changeHardest),
      const SizedBox(height: 8),
      Choice<bool>(
        value: _huts,
        options: {false: S.meetAnywhere, true: S.meetRestaurants},
        onChanged: _toEat,
      ),
      const SizedBox(height: 12),
      if (_coming.length < 2)
        Text(S.meetTooFew, style: Theme.of(context).textTheme.bodyLarge)
      else
        FutureBuilder(key: ValueKey(_question), future: _found, builder: _places),
    ],
  );

  Widget _places(BuildContext context, AsyncSnapshot<List<MeetSuggestion>> found) {
    final text = Theme.of(context).textTheme;
    if (found.connectionState != ConnectionState.done && !found.hasData) {
      return Padding(
        padding: const EdgeInsets.all(28),
        child: Center(
          child: Semantics(label: S.meetSearching, child: const CircularProgressIndicator()),
        ),
      );
    }
    final places = found.data ?? const [];
    if (places.isEmpty) return Text(_huts ? S.meetNoRestaurant : S.meetNone, style: text.bodyLarge);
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

/// Which pistes the search allows for me, since nobody was asked about it.
class _YouSki extends StatelessWidget {
  const _YouSki({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final hardest = context.settings.maxDifficulty;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Row(
          children: [
            DifficultyMark(hardest),
            const SizedBox(width: 12),
            Expanded(child: Text(S.youSki(hardest), style: text.bodyLarge)),
            const SizedBox(width: 12),
            Text(S.change, style: text.labelLarge),
          ],
        ),
      ),
    );
  }
}
