import 'package:ski_core/ski_core.dart';

import '../app_api.dart';
import 'language.dart';

/// The texts in the language in use: `S.start`. Never keep one, it may change.
// ignore: non_constant_identifier_names
Texts get S => language.texts;

/// Every text of the app, in English. Add a text here and use it as `S.name`; the
/// languages in `translations/` override it, and until they do it stays English.
/// See docs/TRANSLATING.md.
class Texts {
  const Texts();

  String get appName => 'Ski Together';

  // tabs
  String get tabTogether => 'Together';
  String get tabDay => 'My day';
  String get tabHistory => 'History';

  // common
  String get cancel => 'Cancel';
  String get notNow => 'Not now';
  String get continueOn => 'Continue';
  String get save => 'Save';
  String get close => 'Close';
  String get done => 'Done';
  String get next => 'Next';
  String get back => 'Back';
  String get you => 'You';
  String get youObject => 'you';
  String get tryAgain => 'Try again';
  String get settings => 'Settings';
  String get lessThanAMinute => 'less than a minute';
  String get justNow => 'just now';
  String ago(String span) => '$span ago';
  List<String> get months => const [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  /// Above the days of a month.
  String monthTitle(int month) => months[month - 1];

  /// "Sat, 16 January".
  String date(DateTime day, {required bool withYear}) =>
      '${weekdays[day.weekday - 1]}, ${day.day} ${months[day.month - 1]}${withYear ? ' ${day.year}' : ''}';
  String get decimalPoint => '.';
  String daysAgo(int n) => ago(dayCount(n));
  String listOf(List<String> names) => names.length < 2
      ? names.join()
      : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  String get tonight => 'tonight';
  String get tomorrowNight => 'tomorrow night';
  String weekdayNight(int weekday) => '${weekdayNames[weekday - 1]} night';
  List<String> get weekdayNames => const [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  List<String> get weekdays => const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  // recording
  String get start => 'Start';
  String get resume => 'Continue';
  String get pause => 'Pause';
  String get stop => 'Stop';
  String get stopTitle => 'End this day?';
  String get stopText => 'It is saved in History. You can start again at any time.';
  String get stopConfirm => 'End and save';
  String get stopKeep => 'Keep recording';
  String get recording => 'Recording';
  String get paused => 'Paused';
  String pausedSince(String time) => 'Paused since $time';
  String get pausedText => 'Nothing is recorded.';
  String get saveFailed => 'Your day cannot be saved';
  String get saveFailedText =>
      'The phone’s storage is probably full. Delete something; the app keeps trying.';
  String get noGps => 'Waiting for GPS';
  String recordingSince(String time) => 'Recording since $time';

  // problems with recording
  String get fix => 'Fix';
  String get later => 'Later';
  Map<RecordingIssue, String> get issueTitles => const {
    RecordingIssue.locationPermission: 'Location is not allowed',
    RecordingIssue.preciseLocation: 'Only rough location is allowed',
    RecordingIssue.locationServiceOff: 'Location is switched off',
    RecordingIssue.notificationPermission: 'Notifications are off',
    RecordingIssue.batteryOptimization: 'Battery saving may stop recording',
    RecordingIssue.backgroundLocation: 'Location is not allowed all the time',
    RecordingIssue.batterySaver: 'Battery saver is on',
  };
  String get notAllAllowed => 'Not everything is allowed yet';

  /// What goes wrong. Also shown under [notAllAllowed], so it has to stand alone.
  Map<RecordingIssue, String> get issueTexts => const {
    RecordingIssue.locationPermission: 'Without your location nothing can be recorded.',
    RecordingIssue.preciseLocation:
        'Your day cannot be recorded like this. The position is off by a kilometre or more.',
    RecordingIssue.locationServiceOff: 'Nothing is recorded while location is off.',
    RecordingIssue.notificationPermission:
        'You see neither that recording runs nor a new meeting point.',
    RecordingIssue.batteryOptimization: 'With the screen off, part of your day may be missing.',
    RecordingIssue.backgroundLocation:
        'If your phone closes the app, recording does not continue by itself.',
    RecordingIssue.batterySaver:
        'With battery saver on and the screen off, nothing is recorded and friends do not see you.',
  };

  // live numbers
  String get speed => 'Speed';
  String get maxSpeed => 'Max speed';
  String get avgSpeed => 'Average';
  String get now => 'Now';
  String get steepness => 'Steepness';
  String get steepest => 'Steepest';
  String get average => 'Average';
  String get altitude => 'Altitude';
  String get highest => 'Highest';
  String get lowest => 'Lowest';
  String get skiDistance => 'Skied';
  String get liftDistance => 'On lifts';
  String get totalDistance => 'Total';
  String get descentLabel => 'Descent';
  String downBy(String height) => '$height down';
  String upBy(String height) => '$height up';
  String get ascent => 'Ascent';
  String get vertical => 'Vertical';
  String get length => 'Length';
  String get time => 'Time';
  String get skiing => 'Skiing';
  String get lifts => 'Lifts';
  String get rest => 'Break';
  String get skiDay => 'Ski day';
  String get runs => 'Runs';
  String get topIn => 'Top in';

  // my day
  String get dayIdleTitle => 'Ready when you are';
  String get dayIdleText =>
      'Press Start at the first lift. Runs, lifts and breaks are found on their own, also off piste.';
  String get dayTimeline => 'Your day';
  String get dayEmpty => 'Your first lift or run shows up here.';
  String get showDay => 'Show this day';
  String get breaks => 'Breaks';
  String get earlier => 'Earlier';
  String get laterOn => 'Later';
  String get segmentRun => 'Run';
  String get segmentLift => 'Lift';
  String get segmentRest => 'Break';

  /// A short stop at the bottom of a lift: a queue, or waiting for friends.
  String get segmentWait => 'Break / wait';
  String get offPiste => 'Off piste';

  // history
  String get historyEmptyTitle => 'No days yet';
  String get historyEmptyText =>
      'Days you record are kept here, on this phone. Coming from another app or phone? Save your days there as GPX or as a backup and bring them along.';
  String get importDays => 'Import days';
  String season(int startYear) => 'Season $startYear/${(startYear + 1) % 100}';
  String get allSeasons => 'All';
  String get bests => 'Personal bests';
  String get bestDay => 'Most descent';
  String get fastestRun => 'Fastest run';
  String get longestRun => 'Longest run';
  String get steepestRun => 'Steepest run';
  String get days => 'Days';
  String dayCount(int n) => n == 1 ? '1 day' : '$n days';
  String runCount(int n) => n == 1 ? '1 run' : '$n runs';
  String liftCount(int n) => n == 1 ? '1 lift' : '$n lifts';
  String get imported => 'Imported';
  String get undoImport => 'Undo';
  String get importReading => 'Reading your days';
  String importProgress(int done, int total) => '$done of $total files';
  String importDone(ImportResult r) {
    final fresh = r.imported + r.extended > 0;
    final known = r.duplicates;
    if (!fresh && known == 0) return 'No ski days found in these files.';
    if (!fresh) {
      return known == 1 ? 'This day was already there.' : 'All $known were already there.';
    }
    return '${[if (r.imported > 0) '${dayCount(r.imported)} added', if (r.extended > 0) '${dayCount(r.extended)} made longer', if (known > 0) known == 1 ? '1 was already there' : '$known were already there'].join(', ')}.';
  }

  String importUnreadable(List<String> files) {
    final more = files.length - 3;
    return 'Could not be read: ${files.take(3).join(', ')}${more > 0 ? ' and $more more' : ''}';
  }

  String get importFailed => 'The files could not be read. Choose GPX files or a zip of them.';
  String get avgSkiSpeed => 'Average speed skiing';
  String get liftDistanceLong => 'Distance on lifts';
  String get totalDistanceLong => 'Distance in total';
  String get highestPoint => 'Highest point';
  String get lowestPoint => 'Lowest point';
  String get steepestPart => 'Steepest part';
  String get avgSlope => 'Average steepness skiing';
  String over(String length) => 'Over $length';
  String get rename => 'Rename';
  String get renameTitle => 'Name of this day';
  String get share => 'Share as GPX';
  String get notesTitle => 'Note and photos';
  String get noteTitle => 'Your note';
  String get noteAdd => 'Write a note';
  String get noteEdit => 'Change the note';
  String get noteHint => 'What was special that day?';
  String get photosAdd => 'Add photos';
  String get photosFailed => 'The photos could not be added. Try again.';
  String photo(int n, int all) => 'Photo $n of $all';
  String get photoDelete => 'Delete photo';
  String get photoDeleted => 'Photo deleted';
  String get shareDay => 'Share this day';
  String get sharePicture => 'Share picture';
  String get shareFailed => 'Sharing did not work. Try again.';
  String get delete => 'Delete';
  String get sessionMissing => 'This day could not be opened.';
  String get more => 'More';
  String get colorBySpeed => 'Speed';
  String get colorBySteepness => 'Steepness';
  String get chartTitle => 'Course of the day';
  String get chartAltitude => 'Altitude';
  String get chartSpeed => 'Speed';
  String get chartByDistance => 'Distance';
  String get chartByTime => 'Time';
  String get fastRide => 'Fastest stretch';
  String get fastRideText =>
      'Over 100 m or more it is the average speed. Tap a line to see it on the map.';
  String get wholeDay => 'Whole day';
  String get numbers => 'Numbers';
  String get recordTime => 'Total time';
  String get showOnMap => 'Show on map';

  // a day in detail
  String get runsAndLifts => 'Runs and lifts';
  String get momentSlider => 'Moment on the map';
  String get largerMap => 'Larger map';
  String get smallerMap => 'Smaller map';
  String get replayStart => 'Play';
  String get replayPause => 'Pause';
  String get replaySpeed => 'Replay speed';
  String get runParts => 'Pistes of this run';
  String partSteepness(String average, String steepest) => '$average steep, up to $steepest';
  String upTo(String speed) => 'max $speed';
  String onAverage(String speed) => 'average $speed';
  String withUnit(String name, String unit) => '$name, $unit';

  // map
  String get locateMe => 'Go to my position';
  String get fitAll => 'Show everybody';
  String get search => 'Search the map';

  /// In the empty search field: what can be typed.
  String get searchHint => 'Lift, piste, hut';
  String get searchClear => 'Clear';
  String get searchNothing => 'Nothing like that on your ski map.';

  /// Buttons above the search results, one word each.
  Map<FindKind, String> get findKinds => const {
    FindKind.hut: 'Huts',
    FindKind.toilets: 'Toilets',
    FindKind.lift: 'Lifts',
    FindKind.piste: 'Pistes',
    FindKind.own: 'My place',
  };
  String get layers => 'Map view';
  String get colorPistes => 'Colour pistes by';
  String get byDifficulty => 'Difficulty';
  String get fadeHarder => 'Fade pistes too hard for me';

  /// A switch: ski routes, drawn as dashed lines, are on the map.
  String get showSkiRoutes => 'Ski routes';
  String get bySteepness => 'Steepness';
  String get steepnessNote => 'Steepness of the piste, not avalanche danger.';
  Map<SteepnessColors, String> get steepnessColors => const {
    SteepnessColors.greenToRed: 'Green to red',
    SteepnessColors.blueToRed: 'Blue to red, also for red-green blindness',
    SteepnessColors.yellowToViolet: 'Yellow to violet',
    SteepnessColors.blues: 'Shades of blue',
    SteepnessColors.grayToRed: 'Only steep parts in red',
  };
  String get noPosition => 'Your position is not known yet. Go outside or wait a moment.';
  String get attribution => '© OpenStreetMap, OpenMapTiles, OpenSkiMap';
  String get mapOffline => 'No connection. Lifts and pistes come from the last visit.';
  String get mapMissing => 'No connection. Lifts and pistes are not on this phone yet.';
  String get mapLoading => 'Loading lifts and pistes';

  // friends
  String get pausedSharing => 'Position hidden';
  String sittingOut(String since) => 'Sitting out since $since';
  String get noPositionYet => 'No position yet';
  String onLift(String name) => 'On $name';
  String get onALift => 'On a lift';
  String skiingOn(String name) => 'Skiing ${_piste(name)}';

  /// "Piste 11" in the middle of a sentence.
  String _piste(String name) => name.startsWith('Piste') ? name.toLowerCase() : name;
  String get skiingOff => 'Skiing off piste';
  String get takingBreak => 'Taking a break';
  String takingBreakSince(String min) => 'Break for $min';
  String seen(String ago) => 'Seen $ago';
  String at(String name, String time) => '$name at $time';
  String since(String name, String time) => '$name since $time';
  String get distance => 'Distance';
  String get lastPlace => 'Last known place';
  String ifTheyStayOn(String piste) => 'If they stay on ${_piste(piste)}';
  String get ifTheyGoOn => 'If they go on soon';
  String get ifTheyTurnOff => 'If they turn off before';
  String get meetThere => 'Meet there';
  String get toTheTop => 'to the top';
  String get toTheBottom => 'to the bottom';
  String probablyAt(String place) =>
      'Probably at the ${place.replaceFirst(RegExp('^[TB]'), place[0].toLowerCase())}';
  String standingOnLift(String name) => 'On $name, not moving';
  String stoppedOn(String piste) => 'Stopped on ${_piste(piste)}';
  String estimatedSince(String ago) => 'Last seen $ago, estimated';
  String lastSeen(String ago) => 'Last seen $ago';
  String lastSeenOn(String ago, String on) => 'Last seen $ago on ${_piste(on)}';
  String lastSeenBattery(String ago, int percent) => 'Last seen $ago, battery was $percent\u00A0%';
  String lastSeenBatterySaver(String ago) => 'Last seen $ago, battery saver is on';
  String get silentGuess => 'Perhaps no reception, or their battery saver is on.';
  String get possibleAccident => 'Possible accident';
  String get possibleAccidentText =>
      'Their phone felt a hard knock while skiing and has not moved since. Perhaps give them a call.';
  String away(String distance) => '$distance away';
  String lowBattery(int percent) => 'Battery $percent\u00A0%';
  String get youNotSharing => 'Press Start so your friends see you';
  String get youNotSharingPaused => 'Paused. Friends see where you stopped.';
  String get showMe => 'Show me';
  String headCount(int n) => n == 1 ? 'Only you' : '$n people';
  String get youPaused => 'Nobody sees where you are.';
  String get youSitOut => 'You are sitting out. The others plan without you.';
  String get joinInAgain => 'Join in';
  String get alone => 'Nobody else is here yet. Invite your friends.';
  String offline(String ago) => 'No connection. Last update $ago.';
  String get connecting => 'Connecting';

  // meeting
  String get whereToMeet => 'Where should we meet?';
  String get meetHere => 'Meet here';

  /// Friends who stand so close that the map shows them as one.
  String get whoIsHere => 'At this place';
  String get meetTitle => 'Good places to meet';
  String get meetNote => 'Times are estimates for the pistes each person skis.';
  String meetShortWay(int people) => 'A short way for $people of you';
  String get meetSearching => 'Looking for places everybody can reach';
  String liftTop(String lift) => 'Top of $lift';
  String liftBottom(String lift) => 'Bottom of $lift';
  String pisteBottom(String piste) => 'Bottom of ${_piste(piste)}';
  String pistesMeet(String one, String other) => 'Where ${_piste(one)} meets ${_piste(other)}';
  String get meetHereTitle => 'Meet at this place?';
  String meetWithout(List<String> names) => 'Without ${listOf(names)}: no current position.';
  String myPlaceOld(String ago) => 'Your position is from $ago.';
  String get meetWho => 'Who is coming?';
  String get meetTooFew => 'Choose at least two people.';
  String meetHardPiste(
    String name,
    String distance,
    Difficulty hardest, {
    required bool ungroomed,
  }) => '$name has to ski $distance of ${pisteKind(hardest, ungroomed: ungroomed)}.';
  String meetHardPisteYou(String distance, Difficulty hardest, {required bool ungroomed}) =>
      'You have to ski $distance of ${pisteKind(hardest, ungroomed: ungroomed)}.';
  String meetNeedsLift(String name) => '$name needs a lift, which may already be closed.';
  String get meetNeedsLiftYou => 'You need a lift, which may already be closed.';
  String get meetNeedLift => 'Some need a lift, which may already be closed.';
  String get meetTimes => 'How long it takes';
  String get meetMoved => 'Meeting point set.';
  String meetReplaceTitle(String old) => 'Replace “$old”?';
  String meetReplaceText(String place) => 'The meeting point would then be “$place”.';
  String get meetReplace => 'Replace';
  String get meetKeep => 'Keep it';
  String youSki(Difficulty hardest) => 'You ski up to ${difficultyColors[hardest]!.toLowerCase()}';
  String get change => 'Change';
  String get meetNone =>
      'No place found that everybody can reach. Long-press the map to choose one yourself.';
  String get meetAnywhere => 'Anywhere';
  String get meetRestaurants => 'Restaurants';
  String get meetNoRestaurant => 'No restaurant on the map that you can reach.';
  String get meetPoint => 'Meeting point';
  String meetBy(String name) => 'Set by $name';
  String get meetByYou => 'Set by you';
  String get meetClear => 'Remove';
  String get meetOwnName => 'Name of the place';
  String meetWait(String time) => 'Longest wait $time';
  Map<PlaceKind, String> get placeKinds => const {
    PlaceKind.hut: 'Hut',
    PlaceKind.restaurant: 'Restaurant',
    PlaceKind.cafe: 'Café',
    PlaceKind.bar: 'Bar',
    PlaceKind.toilets: 'Toilets',
  };
  String placeAway(String time) => '$time from here';
  String get placeHere => 'You are here';
  String noWay(OutOfReach why) => switch (why) {
    OutOfReach.startOffMap => 'You are too far from the lifts and pistes on your map',
    OutOfReach.goalOffMap => 'That place is too far from the lifts and pistes on your map',
    OutOfReach.notConnected => 'No lift or piste leads there from here',
  };
  String get alreadyThere => 'There';
  String get noRoute => 'No way found';

  // groups
  String get noGroupTitle => 'Ski with friends';
  String get noGroupText => 'See each other on the map.';
  String lostGroupTitle(String name) => 'You are no longer in “$name”';
  String groupOverTitle(String name) => '“$name” has ended';
  String get groupOverText => 'Nobody sees you any more.';
  String get lostGroupText =>
      'The group has ended, or an admin removed you. Nobody there sees you any more.';
  String get createGroup => 'Create group';
  String get joinGroup => 'Join group';
  String get invite => 'Invite';
  String get inviteTitle => 'Invite friends';
  String get inviteText => 'Send the link, or let them scan the code.';
  String get inviteShare => 'Send invite';
  String inviteMessage(String link) => 'Ski with me today: $link';
  String get inviteCopy => 'Copy link';
  String get copied => 'Link copied.';
  String get groupName => 'Group name';
  String groupOf(String name) => '$name’s group';
  String get otherServer => 'Use another server';
  String get server => 'Server';
  String get serverHint => 'ski.example.org';
  String get serverHelp => 'Your own server, or that of a friend.';
  String get serverInvalid => 'Type an address like ski.example.org.';
  String serverFound(String name) => 'Connected to $name';
  String get createCode => 'Code for new groups';
  String get createCodeHelp => 'This server asks for a code. Get it from whoever runs it.';
  String get duration => 'How long';
  String get durationToday => 'Today';
  String get durationTomorrow => 'Tomorrow';
  String durationDays(int n) => '$n days';
  String groupLasts(String night) => 'Until $night. The group then ends by itself.';
  String get joinScan => 'Scan QR code';
  String get joinOr => 'or';
  String get joinPaste => 'Paste invite link';
  String get joinInvalid => 'This is not an invite link. Ask for the link or QR code again.';
  String get scanText => 'Point the camera at the QR code on your friend’s phone.';
  String get scanDenied =>
      'The camera is not allowed. Allow it in the phone settings, or paste the link.';
  String joinNamed(String group) => 'Join “$group”?';
  String get joinConfirmTitle => 'Join this group?';
  String get inviteOver => 'This invite is not valid any more';
  String get inviteOverText => 'Ask your friends for a new one.';
  String joinConfirmText(int members, String night) =>
      '${members == 1 ? '1 person' : '$members people'}, until $night';
  String get joinConfirmNote => 'They see where you are while you record.';
  String joinLeavesOld(String name) => 'You leave “$name”.';
  String get join => 'Join';
  String get leaveGroup => 'Leave group';
  String get leaveTitle => 'Leave this group?';
  String get leaveText => 'Your position is deleted from the server. Your recording goes on.';
  String get leave => 'Leave';
  String get sitOut => 'Sit out for a while';
  String get sitOutText => 'Meeting points are planned without you. You stay on the map.';
  String get hideMe => 'Hide my position';
  String get hideMeText => 'Nobody sees where you are. Recording goes on.';
  String get admin => 'Admin';
  String get follower => 'Following in the browser';
  String get leaveOut => 'Leave out for now';
  String get leaveOutText => 'Meeting points are planned without them. They stay on the map.';
  String get countIn => 'Count in again';
  String get countInText => 'Meeting points are planned with them again.';
  String get makeAdmin => 'Make admin';
  String get dropAdmin => 'No longer admin';
  String get removeMember => 'Remove from group';
  String removeTitle(String name) => 'Remove $name from the group?';
  String get removeText =>
      'They no longer see anybody here. The invite link changes, so the old one stops working.';
  String get remove => 'Remove';
  String get memberGone => 'No longer in the group';
  String get editGroup => 'Change group';
  String get lastsUntil => 'How long it lasts';
  String get dayEarlier => 'One day less';
  String get dayLater => 'One day more';
  String get endGroup => 'End group for everyone';
  String endTitle(String name) => 'End “$name” for everyone?';
  String get endText => 'Nobody sees each other any more. Everybody keeps their own recordings.';
  String groupEnds(String night) => 'Until $night';
  String groupError(String code) => switch (code) {
    'offline' => 'No connection. Check your reception and try again.',
    'not_a_server' => 'No group server at this address. Check the spelling.',
    'incompatible' => 'This server runs another version. Update the app or the server.',
    'wrong_create_code' => 'The code is wrong. Ask the person who runs the server.',
    'not_found' => 'This group does not exist any more. Ask for a new invite.',
    'group_full' => 'This group is full.',
    'too_many_requests' => 'Too many attempts. Wait a minute and try again.',
    'member_gone' => 'They have already left the group.',
    'not_admin' => 'Only an admin of the group can do this.',
    'unauthorized' => 'You are no longer in this group. Join again with an invite.',
    'bad_request' => 'The server did not accept this. Check what you typed.',
    _ => 'The server has a problem. Try again in a moment.',
  };

  // lifts and pistes
  Map<LiftType, String> get liftTypes => const {
    LiftType.chairLift: 'Chairlift',
    LiftType.gondola: 'Gondola',
    LiftType.cableCar: 'Cable car',
    LiftType.mixedLift: 'Chair and gondola',
    LiftType.funicular: 'Funicular',
    LiftType.railway: 'Railway',
    LiftType.dragLift: 'Drag lift',
    LiftType.tBar: 'T-bar',
    LiftType.jBar: 'J-bar',
    LiftType.platter: 'Button lift',
    LiftType.ropeTow: 'Rope tow',
    LiftType.magicCarpet: 'Magic carpet',
    LiftType.other: 'Lift',
  };
  String get rideTime => 'Ride time';
  String estimateSource(LiftEstimate e) => switch (e.source) {
    LiftEstimateSource.mine => e.samples == 1 ? 'from your ride' : 'from your ${e.samples} rides',
    LiftEstimateSource.group => 'from ${e.samples} rides of groups',
    LiftEstimateSource.mapData => 'from map data',
    LiftEstimateSource.guess => 'estimated from the type of lift',
  };
  String rideTimeSource(LiftEstimate e) => 'Ride time ${estimateSource(e)}';
  String get heightProfile => 'Height profile';
  String seats(int n) => '$n seats';
  String persons(int n) => '$n persons';
  Map<Difficulty, String> get difficulties => const {
    Difficulty.novice: 'Beginner',
    Difficulty.easy: 'Easy',
    Difficulty.intermediate: 'Medium',
    Difficulty.advanced: 'Hard',
    Difficulty.expert: 'Very hard',
    Difficulty.extreme: 'Extreme',
    Difficulty.freeride: 'Ski route',
    Difficulty.unknown: 'Not graded',
  };
  Map<Difficulty, String> get difficultyColors => const {
    Difficulty.novice: 'Green',
    Difficulty.easy: 'Blue',
    Difficulty.intermediate: 'Red',
    Difficulty.advanced: 'Black',
  };

  /// Follows "1.3 km of" where a way is harder than liked.
  String pisteKind(Difficulty d, {required bool ungroomed}) => switch (d) {
    Difficulty.novice => 'green piste',
    Difficulty.easy => 'blue piste',
    Difficulty.intermediate => 'red piste',
    Difficulty.advanced => 'black piste',
    Difficulty.expert => 'very difficult piste',
    Difficulty.extreme => 'extremely difficult piste',
    Difficulty.freeride when ungroomed => 'ungroomed ski route',
    Difficulty.freeride => 'ski route, which may not be groomed',
    Difficulty.unknown => 'ungraded piste',
  };
  String pisteNumbers(List<String> refs) => 'Pistes ${refs.join(', ')}';
  String pisteNumber(String ref) => 'Piste $ref';
  String get unnamedPiste => 'Piste without a name';

  /// [pistes] as "5 / 7", empty when they have no names.
  String junction(String pistes) => pistes.isEmpty ? 'Junction' : 'Junction $pistes';

  /// For a place without a name.
  String get spot => 'Place on the map';
  String get steepnessAlong => 'Steepness from top to bottom';
  String get noProfile => 'No height data for this one.';

  // settings
  String get yourName => 'Your name';
  String get nameMissing => 'Type your name, so friends know who you are.';
  String get simpleMode => 'Simple mode';
  String get simpleModeText => 'Simple mode is only your max speed and distance.';
  String get showEverything => 'Everything';
  String get whatIsShown => 'What is shown';
  String get chooseShown => 'Choose what is shown';
  String get shownOffer => 'Too many numbers? Choose what is shown';
  String get shownHint => 'Hold a finger on a part to hide it';
  String get shownKept => 'Or choose here. All of it is still recorded.';
  String hidePart(String part) => 'Hide “$part”';
  String partHidden(String part) => '“$part” is hidden. You get it back in the settings.';
  String get shownDescent => 'Descent, runs and lifts';
  String get shownOnMap => 'Numbers above the map';
  String get slopeInPercent => 'Steepness in percent';
  String get slopeInPercentText => '45° are 100%';
  String get yourColor => 'Your colour';
  String colorNumber(int n) => 'Colour $n';
  String get hardestPiste => 'Hardest piste you ski';
  String get hardestPisteText =>
      'Routes and meeting points use harder pistes only if there is no other way.';
  String get askHardest => 'What do you like to ski?';
  String get askHardestText => 'For routes and meeting points. You can change it later.';
  String upToPiste(Difficulty hardest) => 'Up to ${difficultyColors[hardest]!.toLowerCase()}';
  String get appearance => 'Appearance';
  Map<ThemeChoice, String> get themes => const {
    ThemeChoice.system: 'Phone',
    ThemeChoice.light: 'Light',
    ThemeChoice.dark: 'Dark',
  };
  String get language => 'Language';
  String get languageOfPhone => 'As on the phone';
  String get units => 'Units';
  String get steepnessColorsTitle => 'Colours for steepness';
  Map<Units, String> get unitNames => const {Units.metric: 'km, m', Units.imperial: 'mi, ft'};
  String get shareLiftTimes => 'Share lift ride times';
  String get shareLiftTimesText =>
      'Sends “lift, 7:40 min” to your group’s server, without name or date. Makes arrival times better for all.';
  String get joinShortBreaks => 'Short breaks count as skiing';
  String get joinShortBreaksText =>
      'Breaks of up to 5 minutes belong to the run before them. Lengths and speeds stay the same.';
  String get keepScreenOn => 'Keep screen on';
  String get keepScreenOnText => 'While recording. Uses clearly more battery.';
  String get reliability => 'Reliable recording';
  String get reliabilityOk => 'Everything is set.';
  String get about => 'About, licences and map data';
  String version(String v) => 'Version $v';
  String get demoOn => 'Demo day on. Long-press the version again to end it.';
  String get demoOff => 'Demo day off.';
  String get demoBadge => 'Demo';

  // about
  String get aboutTitle => 'About';
  String get aboutText =>
      'Ski Together is free, open source and without ads. Your days stay on this phone and in its own backup. Only a group you join sees where you are, and its server keeps no track of your day.';
  String get aboutData => 'Map data';
  String get aboutLicenses => 'Open-source licences';
  List<(String, String, String)> get dataSources => const [
    (
      'OpenStreetMap contributors',
      'Lifts, pistes and map, ODbL',
      'https://www.openstreetmap.org/copyright',
    ),
    ('OpenSkiMap', 'Prepared ski data, ODbL', 'https://openskimap.org'),
    ('OpenFreeMap and OpenMapTiles', 'Background map', 'https://openfreemap.org'),
    (
      'Terrain tiles',
      'Heights from Mapzen, SRTM, EU-DEM and others',
      'https://github.com/tilezen/joerd/blob/master/docs/attribution.md',
    ),
    (
      'Mapterhorn',
      'Heights of the ground for steepness, from open data of many countries',
      'https://mapterhorn.com/attribution',
    ),
  ];
  String get linkFailed => 'The page could not be opened.';

  // first start
  String get welcome => 'Skiing alone or together?';
  String get solo => 'Just me';
  String get soloText => 'Record my runs and lifts';
  String get withFriends => 'With friends';
  String get withFriendsText => 'See each other on the map';
  String get friendsName => 'What do your friends call you?';

  // asked when Start is pressed
  Map<RecordingIssue, String> get askTitles => const {
    RecordingIssue.locationPermission: 'Your location draws your track',
    RecordingIssue.preciseLocation: 'It needs your exact location',
    RecordingIssue.locationServiceOff: 'Location is switched off',
  };
  Map<RecordingIssue, String> get askTexts => const {
    RecordingIssue.locationPermission: 'Only you see it, and a group if you join one.',
    RecordingIssue.preciseLocation:
        'The rough one is off by a kilometre or more, so your day cannot be recorded.',
    RecordingIssue.locationServiceOff: 'Turn it on for this phone to record.',
  };
  String get keepTitle => 'Keep recording with the screen off';
  String get keepText =>
      'Phones like to stop apps in your pocket. Allow this, so your day is complete.';
  String get prepareTitle => 'Get ready for the slopes';
  String get prepareText => 'Do this now, and keep your gloves on at the lift.';
  Map<RecordingIssue, String> get prepareSteps => const {
    RecordingIssue.locationPermission: 'Location, to draw your track and find lifts and runs',
    RecordingIssue.preciseLocation: 'Exact location, to tell lifts and pistes apart',
    RecordingIssue.locationServiceOff: 'Location switched on',
    RecordingIssue.notificationPermission: 'Notifications, so you see whether it records',
    RecordingIssue.batteryOptimization: 'No battery limits, to go on with the screen off',
    RecordingIssue.backgroundLocation:
        'Location all the time, to go on if your phone closes the app',
    RecordingIssue.batterySaver: 'Battery saver off, to go on with the screen off',
  };
  String get allow => 'Allow';

  // how it works
  String get howTitle => 'How it works';
  List<(String, String)> get how => const [
    (
      'What is recorded',
      'From Start to Stop, your phone stores where you are, about once a second. From that the app finds runs, lifts and breaks, and matches them to the ski map. Everything stays on this phone until you share or delete it. If Android’s own backup is switched on, it brings your days to your next phone, but no photos and no group.',
    ),
    (
      'Who sees you',
      'Nobody, unless you join a group. Then its members see your newest position while you record. The server keeps no track of your day, and forgets the group when it ends. You can hide at any time.',
    ),
    (
      'Without reception',
      'Recording needs no internet. Friends show where they were last, and yours catch up when you are back online.',
    ),
    (
      'Arrival times',
      'Times come from your own lift rides first, then from rides shared by groups, then from map data. Only the lift and its ride time are shared, without your name. You can turn that off.',
    ),
    (
      'Steepness',
      'It comes from terrain heights and your own track. It says nothing about avalanche danger.',
    ),
  ];
  String get howServer => 'Run your own server';
  String get howServerText =>
      'The app and its server are open source. The server is one small program; the project page explains how to set it up.';
  String get howServerOpen => 'Open project page';
  String offlineOffer(String area) => 'Save map of $area?';
  String offlineOfferText(int mb) => 'Works offline, about $mb\u00A0MB';
  String get offlineKeep => 'Save';
  String offlineLoading(String area) => 'Saving map of $area';
  String offlineFailed(String area) => 'Map of $area not saved';
  String get offlineFailedText => 'Try again with a better connection.';
  String get offlineFullText => 'Your phone’s storage is full. Make some room first.';
  String get offlineTitle => 'Offline map';
  String offlineKept(int mb, String date) => '$mb\u00A0MB, saved $date';
  String offlineKeepArea(String area, int mb) => 'Save map of $area, about $mb\u00A0MB';
  String get offlineNowhere => 'Open the app at a ski area to save its map.';
  String get offlineContents => 'Roads, places, woods and water. Hill shading needs a connection.';
  String get refresh => 'Refresh';
  String get samsungTitle => 'On Samsung phones';
  String get samsungText =>
      'If a day still ends early: open the battery settings of your phone and add Ski Together to the apps that never sleep.';

  // piste map
  String get pisteMap => 'Piste map';
  String get normalMap => 'Normal map';
  String pisteMapOf(String name) => 'Piste map of $name';
  String pisteMapText(String host, int mb) =>
      'Comes straight from $host, about $mb\u00A0MB. After that it works offline.';
  String get pisteMapLoad => 'Download';
  String get pisteMapLoading => 'Downloading';
  String get pisteMapPreparing => 'Preparing the map';
  String get pisteMapMoved => 'The resort’s website no longer has it at this address.';
  String get pisteMapPage => 'Open the resort’s page';
  String get pisteMapUnreadable =>
      'This phone could not open the file. The normal map works as before.';
  String get pisteMapNew => 'This piste map is new. It cannot show positions yet.';
  String pisteMapMissing(String names) => 'Not on this map: $names';
  String pisteMapCredits(String owner) => 'Piste map © $owner · positions © OpenStreetMap';
  String get pisteMapNotHere => 'You are not on this piste map.';
  String get pisteMapHold => 'Hold a lift or a piste.';
  String get pisteMapRough =>
      'It is painted, not to scale: positions on it are only roughly right.';

  // notifications
  String get noticeChannel => 'Recording';
  String get noticeChannelText => 'Shown while a ski day is being recorded';
  String get noticePaused => 'Recording paused';
  String get noticeNoGps => 'Recording, waiting for GPS';
  String get noticeNotRecording => 'Nothing is being recorded';
  String get noticeBatterySaverText =>
      'With the screen off, nothing is recorded and friends do not see you. Tap to switch it off.';
  String get noticeBatterySaverChannel => 'Battery saver';
  String get noticeSaveFailed => 'Cannot save: free up storage';
  String get noticeStart => 'Your ski day is saved as you go';
  String noticeNumbers(String distance, String? maxSpeed) =>
      [distance, if (maxSpeed != null) upTo(maxSpeed)].join(' · ');
  String noticeToTheTop(int minutes) => '~$minutes min to the top';
  String get noticeAlmostUp => 'Almost there';
  String get noticeInterrupted => 'Recording was interrupted';
  String get noticeInterruptedText => 'Your phone stopped the app. Tap to continue your day.';
  String get noticeInterruptedChannel => 'Recording interrupted';
  String get noticeStillPaused => 'Still paused. Continue recording?';
  String get noticeStillPausedText => 'You are on the move again.';
  String get noticeStillPausedChannel => 'Recording still paused';
  String get noticeSaved => 'Your day was saved';
  String get noticeSavedText => 'Recording ended by itself.';
  String get noticeSavedChannel => 'Day saved';

  // changing a day
  String get edit => 'Edit';
  String get cutTitle => 'Cut start or end';
  String get cutText =>
      'What you cut off stays on this phone. You can bring it back here at any time.';
  String get cutStart => 'Start';
  String get cutEnd => 'End';
  String get cutWhole => 'Whole recording';
  String get minuteEarlier => 'one minute earlier';
  String get minuteLater => 'one minute later';
  String get splitTitle => 'Split in two';
  String get splitText => 'You get two days, each with its own numbers.';
  String get splitAt => 'Second part starts at';
  String get splitSave => 'Split here';
  String get joinTitle => 'Join with another';
  String get joinText => 'Which recording of this day belongs to it?';
  String get undo => 'Undo';
  String get dayCut => 'Saved';
  String get daySplit => 'These are two days now';
  String get dayJoined => 'This is one day now';
  String get dayDeleted => 'Day deleted';
  String get binTitle => 'Recently deleted';
  String binText(int days) => 'Deleted days stay here for $days days. Then they are gone for good.';
  String keptUntil(String date) => 'Kept until $date';
  String get bringBack => 'Bring back';
  String get dayBack => 'Day is back';
  String get deleteForGood => 'Delete for good';
  String get deleteForGoodTitle => 'Delete this day for good?';
  String get editFailed => 'That did not work. Nothing was changed.';

  // backup
  String get backupTitle => 'Backup';
  String get backupNever => 'No backup yet';
  String backupSaved(String date) => 'Last backup: $date';
  String get backupText =>
      'All days with their photos, your settings and routes in one file. Keep it wherever you like. Restoring never removes a day.';
  String get backupSave => 'Save backup';
  String get backupRestore => 'Restore backup';
  String get gpxSaveAll => 'Save all days as GPX';
  String get backupDone => 'Backup saved.';
  String get gpxSaved => 'Days saved as GPX.';
  String get backupFailed => 'That did not work. Is there enough free space?';
  String get backupTooNew => 'This backup is from a newer version. Update the app first.';

  /// [by] and [place] are null when they are not known.
  String noticeMeet(String? by, String? place, {required bool moved}) => switch ((by, place)) {
    (null, null) => moved ? 'The meeting point was moved' : 'New meeting point',
    (null, _) => moved ? 'Now meet at $place' : 'Meet at $place',
    (_, null) => moved ? '$by moved the meeting point' : '$by set a meeting point',
    (_, _) => moved ? '$by: now meet at $place' : '$by: meet at $place',
  };
  String noticeMeetTime(String time) => 'About $time for you';
  String get noticeMeetTap => 'Tap to see it on the map';
  String get noticeMeetChannel => 'Meeting point';
  String get noticeMeetCancelled => 'Meeting point cancelled';

  String noticeMessage(String by, MessageKind kind) => switch (kind) {
    MessageKind.waiting => '$by is waiting for you',
    MessageKind.onBreak => '$by is having a break',
    MessageKind.goingOn => '$by is moving on',
    MessageKind.comeToMe => '$by: come to me',
    MessageKind.onMyWay => '$by is on the way',
  };
  String get noticeMessageChannel => 'Messages from the group';
  String noticeHelp(String by) => '$by needs help';
  String get noticeHelpChannel => 'Calls for help';
  String get noticeHelpNoPlace => 'Position not known yet. Tap to see more.';
  String noticeHelpOver(String by) => 'The call for help from $by is over';
  String get noticeHelpOverChannel => 'Call for help is over';
  String get noticeHelpLost => 'Your friends no longer see your call for help';
  String get noticeHelpLostText => 'Call 112 if you still need help.';
  // While nothing is recorded, the one notification of my own call for help.
  String get noticeMyHelpNotSent => 'Call for help not sent yet';
  String get noticeMyHelpNotSentText =>
      'If it is urgent, call 112. Your friends hear of it as soon as there is reception.';
  String noticeMyHelpSent(String time) => 'Call for help sent at $time';
  String get noticeMyHelpSentText => 'Tap here when you are fine again.';
  String get noticeMyHelpOver => 'Your call for help is over';
  String get noticeMyHelpOverText => 'Your friends hear of it as soon as there is reception.';
  String get noticeMyHelpInterrupted => 'Your call for help was interrupted';
  String get noticeMyHelpInterruptedText =>
      'Your phone stopped the app. Tap here to keep your call going.';
  String get noticeMemberTap => 'Tap to see where';

  String get noticeSkiTimeStarted => 'Recording started';
  String noticeSkiTimeStartedText(String from, String to) =>
      'Set from $from to $to. Tap to see your day.';
  String get noticeSkiTimeStartedChannel => 'Recording started by itself';
  String get noticeSkiTimeTap => 'Tap to start recording';
  String get noticeSkiTimeTapText => 'Your phone does not let the app start by itself.';
  String get noticeSkiTimeTapChannel => 'Reminder to start recording';

  // recording by itself
  String get skiTimes => 'Record by itself';
  String get skiTimesOff => 'Off';
  String get everyDay => 'Every day';

  /// "Every day", "Mon, Tue" or "Mon–Fri", at the beginning of a sentence.
  String skiDays(Set<int> days) {
    if (days.length == 7) return everyDay;
    String name(int day) => weekdays[day - 1];
    final parts = <String>[];
    for (var day = 1; day <= 7; day++) {
      if (!days.contains(day)) continue;
      final first = day;
      while (days.contains(day + 1)) {
        day++;
      }
      parts.addAll(
        day - first < 2
            ? [for (var d = first; d <= day; d++) name(d)]
            : ['${name(first)}–${name(day)}'],
      );
    }
    final text = parts.join(', ');
    return text[0].toUpperCase() + text.substring(1);
  }

  String skiTimesFromTo(Set<int> days, String from, String to) =>
      '${skiDays(days)} from $from to $to';
  String skiTimesText(Set<int> days, String from, String to) =>
      '${skiTimesFromTo(days, from, to)}, even when the app is closed.';
  String get skiTimesDays => 'Days';
  String get skiTimesFrom => 'From';
  String get skiTimesTo => 'To';
  String get skiTimesLastDay => 'Last day';
  String get skiTimesMissing => 'The app cannot start by itself';
  String skiTimesMissingText(String from) =>
      'Until this is allowed, you get a notification to tap at $from.';

  /// Notifications are not allowed either.
  String get skiTimesMissingNoNotice => 'Until this is allowed, press Start yourself.';
  String get goodToKnow => 'Good to know';
  List<String> skiTimesNotes(String to) => [
    'After $to it stops as soon as you have not skied or taken a lift for an hour.',
    'Pause and Stop work as always. After Stop it does not start again on that day.',
    'Days without a lift or a run are not kept.',
    'While it records, your group sees where you are.',
  ];
  String get skiTimesOffer => 'Start tomorrow without a tap?';
  String get skiTimesChoose => 'Choose times';
  String skiTimesToday(String from) => 'Starts by itself at $from';
  String get skiTimesTodayText => 'Press Start if you want to begin earlier.';
  String get skipToday => 'Not today';
  String get skiTimesSkipped => 'Does not start by itself today';
  String get skiTimesSkippedText => 'You can still press Start.';
  String startAfterAll(String from) => 'Start at $from after all';
  String skiTimesTomorrow(String from) => 'Starts by itself tomorrow at $from';

  /// [weekday] like [DateTime.weekday], within the next seven days.
  String skiTimesNext(int weekday, String from) =>
      'Starts by itself on ${weekdayNames[weekday - 1]} at $from';

  // quick messages and help
  String get messageTitle => 'Tell your friends';
  Map<MessageKind, String> get messages => const {
    MessageKind.waiting: 'Waiting for you',
    MessageKind.onBreak: 'Having a break',
    MessageKind.goingOn: 'Moving on',
    MessageKind.comeToMe: 'Come to me',
    MessageKind.onMyWay: 'On my way',
  };
  String get messageSent => 'Sent to your friends';
  String get helpTitle => 'Call for help';
  String call(String number) => 'Call $number';
  String get helpPosition => 'Your position to read out';
  String get helpNoPosition => 'Looking for your position…';
  String north(String degrees) => 'North $degrees°';
  String south(String degrees) => 'South $degrees°';
  String east(String degrees) => 'East $degrees°';
  String west(String degrees) => 'West $degrees°';
  String helpHeight(String height) => 'Altitude $height';
  String helpAccuracy(String metres) => 'Accurate to $metres';
  String helpPositionOld(String ago) => 'You were here $ago';
  String get helpFriends => 'Your friends';
  String get helpHold => 'Hold to call for help';
  String get helpFriendsText =>
      'Friends who are recording or have the app open see where you are, if you both have reception. This does not call the rescue service.';
  String get helpNotSent => 'Not sent yet';
  String get helpNotSentText =>
      'Your friends do not know yet. Your phone keeps trying until it has reception. If it is urgent, call 112.';
  String get helpNotSentKeepOpen =>
      'Your friends do not know yet. Keep the app open and the screen on until it is sent. If it is urgent, call 112.';
  String helpSent(String time) => 'Sent at $time';
  String get helpNoAnswer => 'No answer yet. If it is urgent, call 112.';
  String get helpNoPlaceSent =>
      'Your phone does not know yet where you are. Keep this page open until it does.';
  String get helpNoPlaceYet =>
      'Your phone does not know yet where you are. As soon as it does, your friends see it too.';
  String get helpMoveKeepOpen => 'If you move, your friends only see it while this page is open.';
  String get helpLost => 'Your friends no longer see your call';
  String get helpLostText =>
      'You are no longer in the group, or it has ended. If you still need help, call 112.';
  String get helpOver => 'I’m fine again';
  String friendNeedsHelp(String ago) => 'Needs help, called $ago';
  String emergencyNumber(EmergencyNumber number) => switch (number) {
    EmergencyNumber.mountainRescue => 'Mountain rescue in Austria',
    EmergencyNumber.europe => 'Emergency number all over Europe',
  };
  String callFailed(String number) => 'The phone app did not open. Dial $number yourself.';
  String skiPatrol(String area) => 'Ski patrol $area';
  String skiPatrolOwn(String area) => 'Ski patrol $area, your number';
  String get patrolHours => 'The ski patrol is there while the lifts run. Otherwise call 112.';
  String patrolSource(String month) => 'Number from the ski area’s own page, checked in $month.';
  String patrolOld(String ago) => 'This is the ski patrol of where you were $ago.';
  String get patrolAdd => 'Add the ski patrol’s number';
  String get patrolOther => 'Another number on the sign?';
  String get patrolChange => 'Change your number';
  String get patrolNumber => 'Number';
  String get patrolHint => 'As on the sign';
  String get patrolNote =>
      'With the country code, like +43, it also works with a SIM card from another country. It stays on this phone, and is there without reception.';
  String get youCalledForHelp => 'You have called for help';
  String get helpWhere => 'Position';
  String get helpWhereUnknown => 'Their phone does not know where they are. Try to call them.';
  String get youAreOnYourWay => 'You have said that you are on your way';
  String youSaid(String message) => 'You: $message';
  String get takeBack => 'Take back';
}

/// Put together from the texts above.
extension ShownParts on Texts {
  Map<ShownPart, String> get shownParts => {
    ShownPart.speed: speed,
    ShownPart.distance: skiDistance,
    ShownPart.descent: shownDescent,
    ShownPart.steepness: steepness,
    ShownPart.altitude: altitude,
    ShownPart.time: time,
    ShownPart.onMap: shownOnMap,
    ShownPart.timeline: runsAndLifts,
    ShownPart.charts: chartTitle,
    ShownPart.fastest: fastRide,
    ShownPart.bests: bests,
  };
}
