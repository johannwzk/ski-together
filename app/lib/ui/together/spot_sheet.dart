import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../common/sheets.dart';
import '../format.dart';
import '../map/place_sign.dart';
import '../services.dart';
import '../strings.dart';
import '../theme/colors.dart';
import 'layers_sheet.dart';
import 'times_to.dart';

/// A hut, a junction or any other point on the map: how long it takes to get
/// there, and what to do about it.
class SpotSheet extends StatelessWidget {
  const SpotSheet({
    super.key,
    required this.title,
    required this.at,
    required this.me,
    required this.actions,
    this.icon,
    this.text,
    this.pistes = const [],
  });

  SpotSheet.place(SkiPlace place, {Key? key, required GeoPoint? me, required Widget actions})
    : this(
        key: key,
        title: placeTitle(place),
        icon: placeIcon(place.kind),
        text: place.name == null ? null : S.placeKinds[place.kind],
        at: place.point,
        me: me,
        actions: actions,
      );

  SpotSheet.junction(Junction junction, {Key? key, required GeoPoint? me, required Widget actions})
    : this(
        key: key,
        title: S.junction(junction.label),
        at: junction.at,
        me: me,
        pistes: junction.pistes,
        actions: actions,
      );

  final String title;
  final IconData? icon;
  final String? text;
  final GeoPoint at;
  final GeoPoint? me;

  /// Those that meet here.
  final List<Piste> pistes;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final ele = at.ele;
    // Sections of one piste are one to whoever skis it.
    final byTitle = {for (final piste in pistes) pisteTitle(piste): piste};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetHeader(
          title,
          leading: icon == null ? null : Icon(icon, size: 28),
          text: switch ([?text, if (ele != null) '${context.fmt.ele(ele)}']) {
            [] => null,
            final parts => parts.join(', '),
          },
        ),
        // First, as a sheet does not show everything at once with large text.
        actions,
        const SizedBox(height: 22),
        for (final MapEntry(key: title, value: piste) in byTitle.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              spacing: 12,
              children: [
                DifficultyMark(piste.difficulty, size: 20),
                Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
                Text(
                  S.difficulties[piste.difficulty]!,
                  style: Theme.of(context).textTheme.bodyMedium!
                      .copyWith(color: context.colors.soft),
                ),
              ],
            ),
          ),
        if (pistes.isNotEmpty) const SizedBox(height: 10),
        TimesTo(at, me: me),
      ],
    );
  }
}
