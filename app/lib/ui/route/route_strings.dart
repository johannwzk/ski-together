import 'package:ski_core/ski_core.dart';

import '../language.dart';
import '../strings.dart';

/// The texts about routes in the language in use, see [S].
// ignore: non_constant_identifier_names
RouteTexts get RouteS => language.routeTexts;

/// All texts about planned routes, in English.
class RouteTexts {
  const RouteTexts();

  // planning
  String get plan => 'Plan a route';
  String get tapGoal => 'Tap where you want to go';
  String get tapStart => 'Tap where to start';
  String get tapNext => 'Tap where to go next';
  String get start => 'Start';
  String get savedRoutes => 'Saved routes';
  String get nothingHere =>
      'Nothing here. Tap a lift, a piste or a hut, or hold your finger on any other place.';
  String get full => 'This route is long enough.';
  String down(String lift) => '$lift down';
  String count(int lifts, int runs) =>
      [if (lifts > 0) S.liftCount(lifts), if (runs > 0 || lifts == 0) S.runCount(runs)].join(', ');
  String about(String duration, String until) => 'about $duration, until\u00A0$until';
  String hard(String distance, Difficulty hardest, {required bool ungroomed}) =>
      '$distance of ${S.pisteKind(hardest, ungroomed: ungroomed)}';

  // saving and sharing
  String get share => 'Share with group';
  String get shareTitle => 'Share the route';
  String get save => 'Save';
  String get saveTitle => 'Save the route';
  String get onlyMe => 'Only for me';
  String get name => 'Name';
  String get nameDefault => 'Our route';
  String get setOff => 'When do you start?';
  String get now => 'Now';
  String get otherTime => 'Other time';
  String tomorrow(String time) => 'Tomorrow $time';
  String get groupEndsBefore => 'The group ends before that.';
  String get shared => 'Everybody in the group sees the route now.';
  String get everybody => 'Everybody';

  /// The people around the one who taps, with them.
  String get onlyNear => 'Only those near you';

  /// "Ben and Cleo", or how many they are.
  String who(List<String> names) => names.length <= 3 ? S.listOf(names) : '${names.length} people';
  String shareWith(String who) => 'Share with $who';
  String sharedWith(String who) => 'Shared with $who.';
  String get saved => 'Route saved.';
  String get deleteTitle => 'Delete this route?';
  String get deleteKeep => 'Keep it';

  // on the way
  String next(String name) => 'Next: $name';
  String last(String name) => 'Last: $name';
  String first(String name) => 'Start: $name';
  String until(String name, String time) => '$name, until\u00A0$time';
  String get done => 'Route finished';
  String get theEnd => 'End';
  String get loading => 'Looking for the way';
  String get unknown => 'Not on your ski map yet';
  String get remove => 'Remove route';
  String get removed => 'Route removed.';
  String get removeMine => 'Remove from my map';
  String get removedMine => 'Removed from your map only.';
  String get removeForAll => 'Remove for everybody';
  String get everybodyHasIt => 'Everybody in the group has it.';
  String get showGroups => 'Show the group’s route';
  String get passed => 'Done';

  // the way to a hut, lift or piste
  String get here => 'Route here';
  String get addStop => 'Add a stop';

  /// On a narrow button.
  String get addHere => 'Add to route';
  String get changeStart => 'Change the start';
  String get replaced => 'Route replaced.';
  String get added => 'Added to the route.';

  /// After the group's route was changed or replaced.
  String get changedMine => 'Changed on your map only.';
  String get shareChanged => 'Share';
  String get endsThere => 'The route already ends there.';

  // places of one's own
  String get savePlace => 'Save this place';
  String get savePlaceTitle => 'Save the place';
  String get deletePlace => 'Delete this place';
  String get placeDeleted => 'Place deleted.';

  // back to the others
  String get backToGroup => 'Back to the group';
  String get backToRoute => 'Back to the route';
  String get catchThem => 'Catch them here';
  String get goOnFrom => 'Go on from here';
  String get theGroup => 'The group';
  String get noWayBack => 'No way back found. Is your position right?';
  String onPiste(String piste) => 'On $piste';
  String pisteStart(String piste) => 'Start of $piste';
  String pisteEnd(String piste) => 'End of $piste';
  String get walk => 'On foot';
  String onFoot(String distance) => '$distance on foot';
}
