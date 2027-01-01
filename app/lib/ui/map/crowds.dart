import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import 'map_hit.dart';
import 'map_icons.dart';
import 'map_people.dart';

/// Where on the screen a place is, null when it is not on this map.
typedef Projection = Offset? Function(GeoPoint at);

/// People whose markers would cover each other, or one who stands where I am or somebody who
/// stands out. Drawn as one sign above the place.
@immutable
class MapCrowd {
  const MapCrowd(this.people);

  final List<MapPerson> people;

  /// So many circles fit into the sign; with more people the last one is a number.
  static const _most = 3;

  List<MapPerson> get shown =>
      people.length <= _most ? people : people.take(_most - 1).toList(growable: false);
  int get more => people.length - shown.length;
  int get circles => shown.length + (more > 0 ? 1 : 0);

  String get icon => ['crowd', for (final p in shown) p.icon, if (more > 0) '$more'].join('+');

  GeoPoint get at {
    var lat = 0.0, lon = 0.0;
    for (final p in people) {
      lat += p.at.lat;
      lon += p.at.lon;
    }
    return GeoPoint(lat / people.length, lon / people.length);
  }

  /// Where on the screen [at] is.
  Offset? on(Projection project) {
    var sum = Offset.zero;
    for (final p in people) {
      final at = project(p.at);
      if (at == null) return null;
      sum += at;
    }
    return sum / people.length.toDouble();
  }

  @override
  bool operator ==(Object other) => other is MapCrowd && listEquals(other.people, people);

  @override
  int get hashCode => Object.hashAll(people);
}

/// What is drawn for [MapPeople].
@immutable
class Markers {
  const Markers({this.single = const [], this.crowds = const [], this.standOut = const []});

  final List<MapPerson> single;
  final List<MapCrowd> crowds;

  /// On top of all the others.
  final List<MapPerson> standOut;

  /// Those who have come some way since their last news.
  Iterable<MapPerson> get trails => [
    ...single,
    for (final c in crowds) ...c.people,
    ...standOut,
  ].where((p) => p.trail.length > 1);

  bool isAlone(MapPerson person) => single.contains(person) || standOut.contains(person);

  /// Who is meant by a tap on the screen, [near] tells where places would be once the map
  /// has gone as near as it goes by itself.
  MapHit? hitAt(Offset tap, Projection project, {required Projection near}) {
    MapPerson? nearest(List<MapPerson> people) {
      MapPerson? found;
      var best = 32.0;
      for (final p in people) {
        final d = switch (project(p.at)) {
          final at? => (at - tap).distance,
          null => double.infinity,
        };
        if (d <= best) (found, best) = (p, d);
      }
      return found;
    }

    if (nearest(standOut) case final person?) return MapHit(person: person);
    for (final crowd in crowds.reversed) {
      final at = crowd.on(project);
      if (at == null) continue;
      final size = crowdSize(crowd.circles);
      final sign = (at - size.bottomCenter(Offset.zero)) & size;
      if (!sign.inflate(5).contains(tap)) continue;
      if (crowd.people.length == 1) return MapHit(person: crowd.people.single);
      return MapHit(crowd: crowd, parts: !_staysTogether(crowd, near));
    }
    if (nearest(single) case final person?) return MapHit(person: person);
    return null;
  }

  static bool _staysTogether(MapCrowd crowd, Projection near) {
    final there = CrowdKeeper().arrange(MapPeople(people: crowd.people), near);
    return there.crowds.length == 1 && there.single.isEmpty;
  }

  @override
  bool operator ==(Object other) =>
      other is Markers &&
      listEquals(other.single, single) &&
      listEquals(other.crowds, crowds) &&
      listEquals(other.standOut, standOut);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(single), Object.hashAll(crowds), Object.hashAll(standOut));
}

/// Packs people together while they are too close to each other on the screen. Remembers who
/// was together: it takes more to part them than it took to meet, so that nothing flickers
/// while the map is zoomed or somebody moves.
class CrowdKeeper {
  /// Logical pixels between the middles. Markers are 41 wide.
  static const _joins = 36.0, _parts = 48.0;

  /// The same between somebody and my own dot, which is smaller.
  static const _covers = 20.0, _uncovers = 30.0;

  List<Set<String>> _together = const [];
  Set<String> _covered = const {};

  Markers arrange(MapPeople all, Projection project) {
    final places = {for (final p in all.people) p.id: ?project(p.at)};
    final free = {
      for (final p in all.people)
        if (!p.standsOut && places.containsKey(p.id)) p.id,
    };

    final groups = [
      for (final before in _together) ?_stillTogether({...before.where(free.remove)}, places, free),
    ];
    groups.addAll([
      for (final id in free) _Group({id}, places),
    ]);
    _join(groups);

    final me = all.me == null ? null : project(all.me!);
    final standOut = [
      for (final p in all.people)
        if (p.standsOut) p,
    ];
    bool isCovered(_Group g) {
      final before = g.ids.any(_covered.contains);
      bool isNear(Offset? at, double least) => at != null && (g.middle - at).distance < least;
      return isNear(me, before ? _uncovers : _covers) ||
          standOut.any((p) => isNear(places[p.id], before ? _parts : _joins));
    }

    final covered = <String>{};
    final single = <MapPerson>[], crowds = <MapCrowd>[];
    for (final group in groups) {
      final people = [
        for (final p in all.people)
          if (group.ids.contains(p.id)) p,
      ];
      if (group.ids.length == 1 && !isCovered(group)) {
        single.add(people.single);
      } else {
        if (group.ids.length == 1) covered.addAll(group.ids);
        crowds.add(MapCrowd(people..sort(_byName)));
      }
    }
    _together = [
      for (final g in groups)
        if (g.ids.length > 1) g.ids,
    ];
    _covered = covered;
    final order = {for (final (i, p) in all.people.indexed) p.id: i};
    return Markers(
      single: single..sort((a, b) => order[a.id]! - order[b.id]!),
      crowds: crowds,
      standOut: standOut,
    );
  }

  /// Whoever is known to be there first. The same order each time, wherever they move.
  static int _byName(MapPerson a, MapPerson b) {
    if (a.old != b.old) return a.old ? 1 : -1;
    final byName = a.name.compareTo(b.name);
    return byName != 0 ? byName : a.id.compareTo(b.id);
  }

  /// What is left of a group of before; whoever went too far is [free] again.
  static _Group? _stillTogether(Set<String> ids, Map<String, Offset> places, Set<String> free) {
    while (ids.length > 1) {
      String? farthest;
      var most = _parts;
      for (final id in ids) {
        final d = (_Group({...ids}..remove(id), places).middle - places[id]!).distance;
        if (d > most) (farthest, most) = (id, d);
      }
      if (farthest == null) return _Group(ids, places);
      ids.remove(farthest);
      free.add(farthest);
    }
    free.addAll(ids);
    return null;
  }

  /// Joins the two nearest, until none are near enough.
  static void _join(List<_Group> groups) {
    while (true) {
      (_Group, _Group)? nearest;
      var least = _joins;
      for (var i = 0; i < groups.length; i++) {
        for (var j = i + 1; j < groups.length; j++) {
          final d = (groups[i].middle - groups[j].middle).distance;
          if (d < least && groups[i].fits(groups[j])) {
            (nearest, least) = ((groups[i], groups[j]), d);
          }
        }
      }
      if (nearest == null) return;
      final (a, b) = nearest;
      groups
        ..remove(b)
        ..[groups.indexOf(a)] = a.and(b);
    }
  }
}

class _Group {
  _Group(this.ids, this.places);

  final Set<String> ids;
  final Map<String, Offset> places;

  late final middle = ids.fold(Offset.zero, (sum, id) => sum + places[id]!) / ids.length.toDouble();

  _Group and(_Group other) => _Group({...ids, ...other.ids}, places);

  /// Whether nobody would be sent away again at the next look.
  bool fits(_Group other) {
    final all = and(other);
    return all.ids.every(
      (id) =>
          (_Group({...all.ids}..remove(id), places).middle - places[id]!).distance <=
          CrowdKeeper._parts,
    );
  }
}
