import 'package:material_ui/material_ui.dart';
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../clock.dart';
import '../format.dart';
import '../services.dart';
import '../strings.dart';
import '../together/friend_status.dart';
import 'route_strings.dart';

/// Whoever only watches in the browser does not ski along.
List<Member> _skiers(GroupView view) => [
  for (final m in view.group?.members ?? const <Member>[])
    if (!m.follower || m.position != null) m,
];

/// Whether I can share with some of the group: not for a server that gives a route to
/// everybody, and it is no question while there is only one other.
bool canChoosePeople(GroupView view) =>
    (view.me?.admin ?? false) && (view.group?.routesForSome ?? false) && _skiers(view).length > 2;

/// The names of the others among [people].
List<String> othersIn(GroupView view, Set<String> people) => [
  for (final m in _skiers(view))
    if (m.id != view.myId && people.contains(m.id)) shortName(m.name),
];

/// Who else has a route for some of the group. Null when nobody else has.
String? sharedWith(GroupView view, Set<String> people) => switch (othersIn(view, people)) {
  [] => null,
  final names => RouteS.sharedWith(RouteS.who(names)),
};

/// What to say once a route is shared.
String sharedText(GroupView view, Set<String>? people) =>
    people == null ? RouteS.shared : sharedWith(view, people) ?? RouteS.saved;

/// Who gets the route: everybody, until a tap leaves somebody out.
class RoutePeople extends StatelessWidget {
  const RoutePeople({super.key, required this.people, required this.onChanged});

  /// Null for everybody.
  final Set<String>? people;
  final ValueChanged<Set<String>?> onChanged;

  @override
  Widget build(BuildContext context) {
    final view = context.services.group.view.value;
    final skiers = _skiers(view);
    final all = {for (final m in skiers) m.id};
    final chosen = people ?? all;
    void choose(Set<String> ids) => onChanged(ids.containsAll(all) ? null : ids);
    final near = _nearMe(context, view);
    final offerNear = near.length > 1 && near.length < all.length && !_isSame(near, chosen);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(S.meetWho, style: Theme.of(context).textTheme.titleSmall),
        Wrap(
          spacing: 8,
          children: [
            for (final m in skiers)
              FilterChip(
                label: Text(m.id == view.myId ? S.you : shortName(m.name)),
                selected: chosen.contains(m.id),
                onSelected: (on) => choose(on ? {...chosen, m.id} : chosen.difference({m.id})),
              ),
          ],
        ),
        if (offerNear || people != null)
          Wrap(
            spacing: 8,
            children: [
              if (offerNear)
                TextButton.icon(
                  onPressed: () => choose(near),
                  icon: const Icon(Icons.near_me_rounded),
                  label: Text(RouteS.onlyNear),
                ),
              if (people != null)
                TextButton.icon(
                  onPressed: () => onChanged(null),
                  icon: const Icon(Icons.groups_rounded),
                  label: Text(RouteS.everybody),
                ),
            ],
          ),
      ],
    );
  }

  static bool _isSame(Set<String> a, Set<String> b) => a.length == b.length && a.containsAll(b);

  /// A few cabins or a wide piste apart.
  static const _nearM = 300;

  /// Those who are where I am, with me. Nobody while that is not known.
  static Set<String> _nearMe(BuildContext context, GroupView view) {
    final live = context.services.recorder.live.value;
    final mine = view.me?.position, last = live.last;
    final (at, lift) = last != null && uiNow().difference(last.time) < oldAfter
        ? (last.geo, _liftOf(live.activity))
        : mine != null && !isOld(mine)
        ? (mine.geo, _liftOf(mine.activity))
        : (null, null);
    final myId = view.myId;
    if (at == null || myId == null) return const {};
    return {
      myId,
      for (final m in _skiers(view))
        if (m.position case final p? when m.id != myId && !isOld(p))
          if (distanceM(at, p.geo) < _nearM || lift != null && _liftOf(p.activity) == lift) m.id,
    };
  }

  static String? _liftOf(Activity? activity) =>
      activity?.kind == ActivityKind.lift ? activity!.featureId : null;
}
