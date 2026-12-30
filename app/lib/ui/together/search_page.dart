import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../format.dart';
import '../map/place_sign.dart';
import '../route/route_mark.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'layers_sheet.dart';
import 'meet_title.dart';

/// Looks for lifts, pistes, huts, toilets and own places by name, by number or just by what
/// is near. Closes with the [Find] that was tapped.
class SearchPage extends StatefulWidget {
  const SearchPage({super.key, required this.me, required this.center});

  final GeoPoint? me;

  /// Where the map looks. What is near comes first while [me] is not known.
  final GeoPoint? center;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _query = TextEditingController();
  final _list = ScrollController();
  FindKind? _kind;
  SkiMap? _map;
  late MapSearch _search;

  @override
  void dispose() {
    _query.dispose();
    _list.dispose();
    super.dispose();
  }

  MapSearch _searchIn(SkiMap map) {
    if (map != _map) {
      _map = map;
      _search = MapSearch(map, own: context.services.routes.book.value.places, words: _words);
    }
    return _search;
  }

  static List<String> _words(Find find) => switch (find.kind) {
    FindKind.lift => [S.findKinds[find.kind]!, S.liftTypes[find.lift!.type]!],
    FindKind.piste => [
      S.findKinds[find.kind]!,
      S.pisteNumber(''),
      S.difficulties[find.piste!.difficulty]!,
      ?S.difficultyColors[find.piste!.difficulty],
    ],
    // Its name may be one that the app has made up.
    FindKind.own => [S.findKinds[find.kind]!, meetTitle(find.own!.label)],
    FindKind.hut || FindKind.toilets => [S.findKinds[find.kind]!, S.placeKinds[find.place!.kind]!],
  };

  void _changed(VoidCallback change) {
    setState(change);
    if (_list.hasClients) _list.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      titleSpacing: 0,
      title: Padding(padding: const EdgeInsets.only(right: 12), child: _field(context)),
    ),
    body: ValueListenableBuilder(
      valueListenable: context.services.mapData.view,
      builder: (context, data, _) {
        final found = _searchIn(data.map)
            .find(_query.text, kind: _kind, near: widget.me ?? widget.center);
        return Column(
          children: [
            _Kinds(
              selected: _kind,
              onTap: (kind) {
                FocusScope.of(context).unfocus();
                _changed(() => _kind = kind == _kind ? null : kind);
              },
            ),
            Expanded(
              child: found.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _nothing(data),
                        style: Theme.of(context).textTheme.bodyLarge,
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.separated(
                      controller: _list,
                      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 12),
                      itemCount: found.length,
                      separatorBuilder: (_, _) => const Divider(indent: 78),
                      itemBuilder: (context, i) => _Row(
                        find: found[i],
                        area: data.map.areas.length > 1 ? _areaOf(found[i], data.map) : null,
                        me: widget.me,
                        onTap: () => Navigator.pop(context, found[i]),
                      ),
                    ),
            ),
          ],
        );
      },
    ),
  );

  /// Nothing found says little while the map is not there.
  static String _nothing(MapDataView data) => switch (data.status) {
    MapDataStatus.loading => S.mapLoading,
    MapDataStatus.offline when data.map.isEmpty => S.mapMissing,
    MapDataStatus.none when data.map.isEmpty => S.noPosition,
    _ => S.searchNothing,
  };

  static String? _areaOf(Find find, SkiMap map) {
    final id = find.areaIds.firstOrNull;
    return map.areas.where((a) => a.id == id).firstOrNull?.name;
  }

  Widget _field(BuildContext context) {
    final c = context.colors;
    return TextField(
      controller: _query,
      autofocus: true,
      autocorrect: false,
      textInputAction: TextInputAction.search,
      textCapitalization: TextCapitalization.sentences,
      style: Theme.of(context).textTheme.titleMedium,
      decoration: InputDecoration(
        hintText: _query.text.isEmpty ? S.searchHint : null,
        fillColor: c.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        suffixIcon: _query.text.isEmpty
            ? null
            : IconButton(
                onPressed: () => _changed(_query.clear),
                tooltip: S.searchClear,
                icon: const Icon(Icons.close_rounded),
              ),
      ),
      onChanged: (_) => _changed(() {}),
      onSubmitted: (_) {
        final best = _search.find(
          _query.text,
          kind: _kind,
          near: widget.me ?? widget.center,
          max: 1,
        );
        if (_query.text.trim().isNotEmpty && best.isNotEmpty) Navigator.pop(context, best.single);
      },
    );
  }
}

/// Four large buttons to see only huts, toilets, lifts or pistes.
class _Kinds extends StatelessWidget {
  const _Kinds({required this.selected, required this.onTap});

  final FindKind? selected;
  final ValueChanged<FindKind> onTap;

  static const _icons = {
    FindKind.hut: Icons.restaurant_rounded,
    FindKind.toilets: Icons.wc_rounded,
    FindKind.lift: Icons.arrow_upward_rounded,
    FindKind.piste: Icons.downhill_skiing_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        spacing: 8,
        children: [
          for (final MapEntry(key: kind, value: icon) in _icons.entries)
            Expanded(
              child: Semantics(
                button: true,
                selected: kind == selected,
                child: Material(
                  color: kind == selected ? c.ink : c.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: kind == selected ? c.ink : c.line, width: 1.5),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onTap(kind),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
                      child: Column(
                        children: [
                          Icon(icon, size: 26, color: kind == selected ? c.surface : c.ink),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              S.findKinds[kind]!,
                              style: Theme.of(context).textTheme.titleSmall!
                                  .copyWith(color: kind == selected ? c.surface : c.ink),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.find, required this.area, required this.me, required this.onTap});

  final Find find;
  final String? area;
  final GeoPoint? me;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final title = findTitle(find);
    final kind = switch (find) {
      Find(:final lift?) => S.liftTypes[lift.type]!,
      Find(:final place?) => S.placeKinds[place.kind]!,
      Find(own: _?) => S.findKinds[find.kind]!,
      _ => S.difficulties[find.piste!.difficulty]!,
    };
    final away = me == null ? null : '${context.fmt.distance(find.distanceFrom(me!))}';
    // Large text needs the whole width for the name.
    final wide = MediaQuery.textScalerOf(context).scale(10) > 12;
    final below = [if (kind != title) kind, ?area, if (wide) ?away];
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            SizedBox(width: 48, child: Center(child: FindMark(find))),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: text.titleMedium),
                  if (below.isNotEmpty)
                    Text(
                      facts(below),
                      style: text.bodyMedium!.copyWith(color: context.colors.soft),
                    ),
                ],
              ),
            ),
            if (away != null && !wide) ...[
              const SizedBox(width: 12),
              Text(away, style: text.bodyMedium!.copyWith(color: context.colors.soft)),
            ],
          ],
        ),
      ),
    );
  }
}

/// "Zeinisabfahrt", or "Piste 25" where the map knows only the number.
String findTitle(Find find) => switch (find) {
  Find(:final place?) => placeTitle(place),
  Find(:final own?) => meetTitle(own.label),
  Find(:final lift?) => liftTitle(lift),
  Find(:final name?) => name,
  Find(:final ref?) => S.pisteNumber(ref),
  _ => S.unnamedPiste,
};

/// The sign of a hut, an arrow for a lift, the number of a piste in its colour.
class FindMark extends StatelessWidget {
  const FindMark(this.find, {super.key, this.size = 40});

  final Find find;
  final double size;

  @override
  Widget build(BuildContext context) => switch (find) {
    Find(at: _?) => SizedBox.square(
      dimension: size,
      child: FittedBox(
        child: CustomPaint(
          size: placeSignSize,
          painter: _PlaceSign(find.place?.kind, dark: context.isDark),
        ),
      ),
    ),
    Find(:final piste?) =>
      find.ref == null
          ? RouteMark(piste: piste, size: size)
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: DifficultyMark(piste.difficulty, size: size, label: find.ref),
            ),
    _ => RouteMark(size: size),
  };
}

class _PlaceSign extends CustomPainter {
  const _PlaceSign(this.kind, {required this.dark});

  /// Null for a place of one's own.
  final PlaceKind? kind;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) => switch (kind) {
    final kind? => paintPlaceSign(canvas, kind, dark: dark),
    _ => paintOwnPlaceSign(canvas, dark: dark),
  };

  @override
  bool shouldRepaint(_PlaceSign old) => old.kind != kind || old.dark != dark;
}
