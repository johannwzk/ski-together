import 'package:flutter/foundation.dart';
import 'package:ski_core/ski_core.dart';

import '../common/avatar.dart';

/// A person on the map. [note] replaces the name when the position is old.
@immutable
class MapPerson {
  const MapPerson({
    required this.id,
    required this.name,
    required this.color,
    required this.at,
    this.old = false,
    this.guessed = false,
    this.urgent = false,
    this.leads = false,
    this.watched = false,
    this.note,
    this.trail = const [],
    this.seen,
    this.opacity = 1,
    this.before,
  });

  final String id;
  final String name;
  final int color;
  final GeoPoint at;
  final bool old;

  /// Without news for a while, so that [at] is only where they probably are. Drawn hollow.
  final bool guessed;

  /// They need help, or may: marked in red, and never hidden among others.
  final bool urgent;

  /// Leads the group, and wears a crown.
  final bool leads;

  /// Chosen by a tap, so that the map shows them alone.
  final bool watched;
  final String? note;

  /// The way from their last known place to [at], once that is some time ago, and how long.
  final List<GeoPoint> trail;
  final String? seen;

  /// Below 1 while they come up here and go out at the place [before].
  final double opacity;
  final GeoPoint? before;

  /// Keeps a marker of their own, however many others are around.
  bool get standsOut => urgent || watched;

  /// Name of the image drawn for this person, see `map_icons.dart`.
  String get icon => [
    'person-${initialsOf(name)}-${color.toRadixString(16)}',
    if (guessed) 'guessed' else if (old) 'old',
    if (urgent) 'urgent',
    if (leads) 'leads',
  ].join('-');

  @override
  bool operator ==(Object other) =>
      other is MapPerson &&
      other.id == id &&
      other.name == name &&
      other.color == color &&
      other.at == at &&
      other.old == old &&
      other.guessed == guessed &&
      other.urgent == urgent &&
      other.leads == leads &&
      other.watched == watched &&
      other.note == note &&
      other.seen == seen &&
      other.opacity == opacity &&
      other.before == before &&
      listEquals(other.trail, trail);

  @override
  int get hashCode =>
      Object.hash(id, name, color, at, old, guessed, urgent, watched, note, seen, opacity);
}

/// Everybody else on a map. Changes far more often than the rest of it.
@immutable
class MapPeople {
  const MapPeople({this.people = const [], this.me});

  static const nobody = MapPeople();

  /// The last one is drawn on top.
  final List<MapPerson> people;

  /// Where I am, whose own dot is not to be covered.
  final GeoPoint? me;

  @override
  bool operator ==(Object other) =>
      other is MapPeople && other.me == me && listEquals(other.people, people);

  @override
  int get hashCode => Object.hash(me, Object.hashAll(people));
}
