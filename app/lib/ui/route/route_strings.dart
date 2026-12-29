import '../strings.dart';

/// All texts about planned routes.
abstract final class RouteS {
  // planning
  static const plan = 'Plan a route';
  static const tapStart = 'Tap where to start';
  static const tapNext = 'Tap what comes next';
  static const end = 'No lift leads on from here';
  static const startHere = 'Start where I am';
  static const start = 'Start';
  static const undo = 'Undo';
  static const startOver = 'Start over';
  static const startedOver = 'Route cleared.';
  static const savedRoutes = 'Saved routes';
  static const nothingHere = 'Nothing here. Tap a lift or a piste.';
  static const nothingAround = 'No lift near you. Tap where to start.';
  static const noWay = 'No way there from here.';
  static const full = 'This route is long enough.';
  static String down(String lift) => '$lift down';
  static String via(List<String> names) => 'via ${names.join(', ')}';
  static String count(int lifts, int runs) =>
      [if (lifts > 0) S.liftCount(lifts), if (runs > 0 || lifts == 0) S.runCount(runs)].join(', ');
  static String about(String duration, String until) => 'about $duration, until $until';
  static String hard(String distance, String color) => '$distance of $color piste';

  // saving and sharing
  static const share = 'Share with group';
  static const save = 'Save';
  static const saveTitle = 'Save the route';
  static const onlyMe = 'Only for me';
  static const name = 'Name';
  static const nameDefault = 'Our route';
  static const setOff = 'When do you start?';
  static const now = 'Now';
  static const otherTime = 'Other time';
  static String tomorrow(String time) => 'Tomorrow $time';
  static const groupEndsBefore = 'The group ends before that.';
  static const shared = 'Everybody in the group sees the route now.';
  static const saved = 'Route saved.';
  static const deleteTitle = 'Delete this route?';
  static const deleteKeep = 'Keep it';

  // on the way
  static String next(String name) => 'Next: $name';
  static String last(String name) => 'Last: $name';
  static String first(String name) => 'Start: $name';
  static String until(String name, String time) => '$name, until $time';
  static const done = 'Route finished';
  static const theEnd = 'End';
  static const loading = 'Looking for the way';
  static const unknown = 'Not on your ski map yet';
  static const change = 'Change route';
  static const stop = 'Stop this route';
  static const stopForAll = 'Remove for everybody';
  static const stopForAllTitle = 'Remove the route?';
  static const stopForAllText = 'It disappears for the whole group.';
  static const stopForAllKeep = 'Keep it';
  static const passed = 'Done';

  // back to the others
  static const backToGroup = 'Back to the group';
  static const backToRoute = 'Back to the route';
  static const catchThem = 'Catch them here';
  static const goOnFrom = 'Go on from here';
  static const theGroup = 'The group';
  static const noWayBack = 'No way back found. Is your position right?';
  static String onPiste(String piste) => 'On $piste';
  static String pisteStart(String piste) => 'Start of $piste';
  static String pisteEnd(String piste) => 'End of $piste';
  static const walk = 'On foot';
}
