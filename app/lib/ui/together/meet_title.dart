import 'package:ski_core/ski_core.dart';

import '../strings.dart';

/// The name of a meeting point in my language. Phones send the names they make
/// up in English, so that everybody can read "Top of Versingbahn" in their own.
/// What somebody typed stays as it is.
String meetTitle(String label) {
  if (label.isEmpty) return S.meetPoint;
  if (_plain[label] case final own?) return own();
  if (_topOf.firstMatch(label) case final m?) return S.liftTop(m[1]!);
  if (_bottomOf.firstMatch(label) case final m?) return S.liftBottom(m[1]!);
  if (_crossing.firstMatch(label) case final m?) {
    return S.pistesMeet(_pisteTitle(m[1]!), _pisteTitle(m[2]!));
  }
  if (_junction.firstMatch(label) case final m?) return S.junction(m[1]!);
  return _pisteTitle(label);
}

/// What the names that are sent are made of.
const sentTexts = Texts();

final _plain = {
  sentTexts.meetPoint: () => S.meetPoint,
  sentTexts.unnamedPiste: () => S.unnamedPiste,
  sentTexts.spot: () => S.spot,
  sentTexts.junction(''): () => S.junction(''),
  for (final kind in PlaceKind.values) sentTexts.placeKinds[kind]!: () => S.placeKinds[kind]!,
};
final _topOf = RegExp('^${sentTexts.liftTop('(.+)')}\$');
final _bottomOf = RegExp('^${sentTexts.liftBottom('(.+)')}\$');
final _junction = RegExp('^${sentTexts.junction('(.+)')}\$');
final _crossing = RegExp(r'^Where (.+) meets (.+)$');
final _numbered = RegExp(r'^[Pp]iste (\d.*)$');

String _pisteTitle(String name) => switch (_numbered.firstMatch(name)) {
  final m? => S.pisteNumber(m[1]!),
  _ => name,
};
