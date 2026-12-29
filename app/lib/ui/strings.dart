import 'package:ski_core/ski_core.dart';

import '../app_api.dart';

/// Every text of the app, so that translations can follow.
abstract final class S {
  static const appName = 'Ski Together';

  // tabs
  static const tabTogether = 'Together';
  static const tabDay = 'My day';
  static const tabHistory = 'History';

  // common
  static const cancel = 'Cancel';
  static const notNow = 'Not now';
  static const continueOn = 'Continue';
  static const save = 'Save';
  static const close = 'Close';
  static const done = 'Done';
  static const next = 'Next';
  static const back = 'Back';
  static const you = 'You';
  static const youObject = 'you';
  static const tryAgain = 'Try again';
  static const settings = 'Settings';
  static const lessThanAMinute = 'less than a minute';
  static const justNow = 'just now';
  static String ago(String span) => '$span ago';
  static const months = [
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
  static const tonight = 'tonight';
  static const tomorrowNight = 'tomorrow night';
  static String weekdayNight(int weekday) =>
      '${const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][weekday - 1]} night';
  static const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  // recording
  static const start = 'Start';
  static const resume = 'Continue';
  static const pause = 'Pause';
  static const stop = 'Stop';
  static const stopTitle = 'End this day?';
  static const stopText = 'It is saved in History. You can start again at any time.';
  static const stopConfirm = 'End and save';
  static const stopKeep = 'Keep recording';
  static const recording = 'Recording';
  static const paused = 'Paused';
  static String pausedSince(String time) => 'Paused since $time';
  static const pausedText = 'Nothing is recorded.';
  static const saveFailed = 'Your day cannot be saved';
  static const saveFailedText =
      'The phone’s storage is probably full. Delete something; the app keeps trying.';
  static const mayStop = 'Your phone may stop the recording';
  static const noGps = 'Waiting for GPS';
  static String recordingSince(String time) => 'Recording since $time';

  // problems with recording
  static const fix = 'Fix';
  static const later = 'Later';
  static const issueTitles = {
    RecordingIssue.locationPermission: 'Location is not allowed',
    RecordingIssue.preciseLocation: 'Only rough location is allowed',
    RecordingIssue.locationServiceOff: 'Location is switched off',
    RecordingIssue.notificationPermission: 'Notifications are off',
    RecordingIssue.batteryOptimization: 'Battery saving may stop recording',
    RecordingIssue.backgroundLocation: 'Recording cannot restart by itself',
  };
  static const issueTexts = {
    RecordingIssue.locationPermission: 'Without it nothing can be recorded.',
    RecordingIssue.preciseLocation:
        'Allow precise location, or lifts and pistes cannot be told apart.',
    RecordingIssue.locationServiceOff: 'Turn on location in your phone settings.',
    RecordingIssue.notificationPermission:
        'The notification shows that recording runs while the screen is off.',
    RecordingIssue.batteryOptimization: 'Allow the app to run in the background without limits.',
    RecordingIssue.backgroundLocation: 'Allow location all the time. If Android ever closes the app, only then may recording continue by itself.',
  };

  // live numbers
  static const speed = 'Speed';
  static const maxSpeed = 'Max speed';
  static const avgSpeed = 'Average';
  static const now = 'Now';
  static const degrees = 'degrees';
  static const steepness = 'Steepness';
  static const steepest = 'Steepest';
  static const average = 'Average';
  static const altitude = 'Altitude';
  static const highest = 'Highest';
  static const lowest = 'Lowest';
  static const skiDistance = 'Skied';
  static const liftDistance = 'On lifts';
  static const totalDistance = 'Total';
  static const descentLabel = 'Descent';
  static const down = 'down';
  static const up = 'up';
  static const ascent = 'Ascent';
  static const vertical = 'Vertical';
  static const length = 'Length';
  static const time = 'Time';
  static const skiing = 'Skiing';
  static const lifts = 'Lifts';
  static const rest = 'Break';
  static const skiDay = 'Ski day';
  static const runs = 'Runs';
  static const topIn = 'Top in';

  // my day
  static const dayIdleTitle = 'Ready when you are';
  static const dayIdleText =
      'Press Start at the first lift. Runs, lifts and breaks are found on their own, also off piste.';
  static const dayTimeline = 'Your day';
  static const dayEmpty = 'Your first lift or run shows up here.';
  static const showDay = 'Show this day';
  static const breaks = 'Breaks';
  static const earlier = 'Earlier';
  static const laterOn = 'Later';
  static const segmentRun = 'Run';
  static const segmentLift = 'Lift';
  static const segmentRest = 'Break';
  static const offPiste = 'Off piste';

  // history
  static const historyEmptyTitle = 'No days yet';
  static const historyEmptyText =
      'Days you record are kept here, only on this phone. Coming from another app? Export your days there as GPX and bring them along.';
  static const importGpx = 'Import GPX files';
  static String season(int startYear) => 'Season $startYear/${(startYear + 1) % 100}';
  static const allSeasons = 'All';
  static const days = 'Days';
  static String dayCount(int n) => n == 1 ? '1 day' : '$n days';
  static String runCount(int n) => n == 1 ? '1 run' : '$n runs';
  static String liftCount(int n) => n == 1 ? '1 lift' : '$n lifts';
  static const imported = 'Imported';
  static const undoImport = 'Undo';
  static const importReading = 'Reading your days';
  static String importProgress(int done, int total) => '$done of $total files';
  static String importDone(ImportResult r) {
    final fresh = r.imported + r.extended > 0;
    final known = r.duplicates;
    if (!fresh && known == 0) return 'No ski days found in these files.';
    if (!fresh) return known == 1 ? 'This day was already there.' : 'All $known were already there.';
    return '${[
      if (r.imported > 0) '${dayCount(r.imported)} added',
      if (r.extended > 0) '${dayCount(r.extended)} made longer',
      if (known > 0) known == 1 ? '1 was already there' : '$known were already there',
    ].join(', ')}.';
  }

  static String importUnreadable(List<String> files) {
    final more = files.length - 3;
    return 'Could not be read: ${files.take(3).join(', ')}${more > 0 ? ' and $more more' : ''}';
  }

  static const importFailed = 'The files could not be read. Choose GPX files or a zip of them.';
  static const avgSkiSpeed = 'Average speed skiing';
  static const liftDistanceLong = 'Distance on lifts';
  static const totalDistanceLong = 'Distance in total';
  static const highestPoint = 'Highest point';
  static const lowestPoint = 'Lowest point';
  static const steepestPart = 'Steepest part';
  static const avgSlope = 'Average steepness skiing';
  static const deleteKeep = 'Keep it';
  static String over(String length) => 'Over $length';
  static const chartHint = 'Touch the chart to see one moment, also on the map.';
  static String chartAt(String time, String distance) => '$time, after $distance';
  static const rename = 'Rename';
  static const renameTitle = 'Name of this day';
  static const share = 'Share as GPX';
  static const shareFailed = 'Sharing did not work. Try again.';
  static const delete = 'Delete';
  static const deleteTitle = 'Delete this day?';
  static const deleteText = 'The track and all its numbers are removed for good.';
  static const sessionMissing = 'This day could not be opened.';
  static const more = 'More';
  static const colorBySpeed = 'Speed';
  static const colorBySteepness = 'Steepness';
  static const chartTitle = 'Course of the day';
  static const chartAltitude = 'Altitude';
  static const chartSpeed = 'Speed';
  static const chartByDistance = 'Distance';
  static const chartByTime = 'Time';
  static const fastRide = 'Fastest stretch';
  static const fastRideText = 'Average speed over the whole stretch.';
  static const numbers = 'Numbers';
  static const recordTime = 'Total time';
  static const showOnMap = 'Show on map';

  // map
  static const locateMe = 'Go to my position';
  static const fitAll = 'Show everybody';
  static const layers = 'Map colours';
  static const colorPistes = 'Colour pistes by';
  static const byDifficulty = 'Difficulty';
  static const bySteepness = 'Steepness';
  static const steepnessNote =
      'Steepness of the piste itself, from terrain data. It says nothing about avalanche danger.';
  static const noPosition = 'Your position is not known yet. Go outside or wait a moment.';
  static const attribution = '© OpenStreetMap, OpenMapTiles, OpenSkiMap';
  static const mapOffline = 'No connection. Lifts and pistes come from the last visit.';
  static const mapLoading = 'Loading lifts and pistes';

  // friends
  static const pausedSharing = 'Position hidden';
  static String sittingOut(String since) => 'Sitting out since $since';
  static const noPositionYet = 'No position yet';
  static String onLift(String name) => 'On $name';
  static const onALift = 'On a lift';
  static String skiingOn(String name) => 'Skiing ${_piste(name)}';

  /// "Piste 11" in the middle of a sentence.
  static String _piste(String name) => name.startsWith('Piste') ? name.toLowerCase() : name;
  static const skiingOff = 'Skiing off piste';
  static const takingBreak = 'Taking a break';
  static String takingBreakSince(String min) => 'Break for $min';
  static String seen(String ago) => 'Seen $ago';
  static const probablyHere = 'probably here';
  static String at(String name, String time) => '$name at $time';
  static String since(String name, String time) => '$name since $time';
  static const distance = 'Distance';
  static const lastPlace = 'Last known place';
  static String ifTheyStayOn(String piste) => 'If they stay on ${_piste(piste)}';
  static const ifTheyGoOn = 'If they go on soon';
  static const ifTheyTurnOff = 'If they turn off before';
  static const meetThere = 'Meet there';
  static const toTheTop = 'to the top';
  static const toTheBottom = 'to the bottom';
  static String probablyAt(String place) =>
      'Probably at the ${place.replaceFirst(RegExp('^[TB]'), place[0].toLowerCase())}';
  static String standingOnLift(String name) => 'On $name, not moving';
  static String stoppedOn(String piste) => 'Stopped on ${_piste(piste)}';
  static String estimatedSince(String ago) => 'Last seen $ago, estimated';
  static String lastSeen(String ago) => 'Last seen $ago';
  static String lastSeenOn(String ago, String on) => 'Last seen $ago on ${_piste(on)}';
  static String lastSeenBattery(String ago, int percent) =>
      'Last seen $ago, battery was $percent %';
  static String away(String distance) => '$distance away';
  static String lowBattery(int percent) => 'Battery $percent %';
  static const youNotSharing = 'Press Start so your friends see you';
  static const youNotSharingPaused = 'Paused. Friends see where you stopped.';
  static const showMe = 'Show me';
  static String headCount(int n) => n == 1 ? 'Only you' : '$n people';
  static const youPaused = 'Nobody sees where you are.';
  static const youSitOut = 'You are sitting out. The others plan without you.';
  static const joinInAgain = 'Join in';
  static const alone = 'Nobody else is here yet. Invite your friends.';
  static String offline(String ago) => 'No connection. Last update $ago.';
  static const connecting = 'Connecting';

  // meeting
  static const whereToMeet = 'Where should we meet?';
  static const meetHere = 'Meet here';
  static const meetTitle = 'Good places to meet';
  static const meetNote = 'Times are estimates for the pistes each person skis.';
  static const meetNeedsGroup = 'Create or join a group first to set a meeting point.';
  static const meetSearching = 'Looking for places everybody can reach';
  static String liftTop(String lift) => 'Top of $lift';
  static String liftBottom(String lift) => 'Bottom of $lift';
  static String pisteBottom(String piste) => 'Bottom of ${_piste(piste)}';
  static const meetHereTitle = 'Meet at this place?';
  static String meetWithout(List<String> names) =>
      'Without ${names.join(' and ')}: no current position.';
  static const meetWho = 'Who is coming?';
  static const meetTooFew = 'Choose at least two people.';
  static String meetHardPiste(String name, String distance, String color) =>
      '$name has to ski $distance of $color piste.';
  static String meetHardPisteYou(String distance, String color) =>
      'You have to ski $distance of $color piste.';
  static String meetNeedsLift(String name) => '$name needs a lift, which may already be closed.';
  static const meetNeedsLiftYou = 'You need a lift, which may already be closed.';
  static const meetNeedLift = 'Some need a lift, which may already be closed.';
  static const meetTimes = 'How long it takes';
  static const meetMoved = 'Meeting point set.';
  static String meetReplaceTitle(String old) => 'Replace “$old”?';
  static String meetReplaceText(String place) => 'The meeting point would then be “$place”.';
  static const meetReplace = 'Replace';
  static const meetKeep = 'Keep it';
  static String youSki(Difficulty hardest) =>
      'You ski up to ${difficultyColors[hardest]!.toLowerCase()}';
  static const change = 'Change';
  static const meetNone =
      'No place found that everybody can reach. Long-press the map to choose one yourself.';
  static const meetPoint = 'Meeting point';
  static String meetBy(String name) => 'Set by $name';
  static const meetClear = 'Remove';
  static const meetOwnName = 'Name of the place';
  static const meetOwnDefault = 'Meeting point';
  static String meetWait(String time) => 'Longest wait $time';
  static const placeKinds = {
    PlaceKind.hut: 'Hut',
    PlaceKind.restaurant: 'Restaurant',
    PlaceKind.cafe: 'Café',
    PlaceKind.bar: 'Bar',
    PlaceKind.toilets: 'Toilets',
  };
  static String placeAway(String time) => '$time from here';
  static const placeHere = 'You are here';
  static const placeNoWay = 'No way there found on your pistes';
  static const alreadyThere = 'there';
  static const noRoute = 'no way found';

  // groups
  static const noGroupTitle = 'Ski with friends';
  static const noGroupText = 'See each other on the map.';
  static String lostGroupTitle(String name) => 'You are no longer in “$name”';
  static String groupOverTitle(String name) => '“$name” has ended';
  static const groupOverText = 'Nobody sees you any more.';
  static const lostGroupText =
      'The group has ended, or an admin removed you. Nobody there sees you any more.';
  static const createGroup = 'Create group';
  static const joinGroup = 'Join group';
  static const invite = 'Invite';
  static const inviteTitle = 'Invite friends';
  static const inviteText = 'Send the link, or let them scan the code.';
  static const inviteShare = 'Send invite';
  static String inviteMessage(String link) => 'Ski with me today: $link';
  static const inviteCopy = 'Copy link';
  static const copied = 'Link copied.';
  static const groupName = 'Group name';
  static String groupOf(String name) => '$name’s group';
  static const otherServer = 'Use another server';
  static const server = 'Server';
  static const serverHint = 'ski.example.org';
  static const serverHelp = 'Your own server, or that of a friend.';
  static const serverInvalid = 'Type an address like ski.example.org.';
  static String serverFound(String name) => 'Connected to $name';
  static const createCode = 'Code for new groups';
  static const createCodeHelp = 'This server asks for a code. Get it from whoever runs it.';
  static const duration = 'How long';
  static const durationToday = 'Today';
  static const durationTomorrow = 'Tomorrow';
  static String durationDays(int n) => '$n days';
  static String groupLasts(String night) => 'Until $night. The group then ends by itself.';
  static const joinScan = 'Scan QR code';
  static const joinOr = 'or';
  static const joinPaste = 'Paste invite link';
  static const joinInvalid = 'This is not an invite link. Ask for the link or QR code again.';
  static const scanText = 'Point the camera at the QR code on your friend’s phone.';
  static const scanDenied =
      'The camera is not allowed. Allow it in the phone settings, or paste the link.';
  static String joinNamed(String group) => 'Join “$group”?';
  static const joinConfirmTitle = 'Join this group?';
  static String joinConfirmText(int members, String night) =>
      '${members == 1 ? '1 person' : '$members people'}, until $night';
  static const joinConfirmNote = 'They see where you are while you record.';
  static String joinLeavesOld(String name) => 'You leave “$name”.';
  static const join = 'Join';
  static const leaveGroup = 'Leave group';
  static const leaveTitle = 'Leave this group?';
  static const leaveText = 'Your position is deleted from the server. Your recording goes on.';
  static const leave = 'Leave';
  static const sitOut = 'Sit out for a while';
  static const sitOutText = 'Meeting points are planned without you. You stay on the map.';
  static const hideMe = 'Hide my position';
  static const hideMeText = 'Nobody sees where you are. Recording goes on.';
  static const admin = 'Admin';
  static const follower = 'Following in the browser';
  static const leaveOut = 'Leave out for now';
  static const leaveOutText = 'Meeting points are planned without them. They stay on the map.';
  static const countIn = 'Count in again';
  static const countInText = 'Meeting points are planned with them again.';
  static const makeAdmin = 'Make admin';
  static const dropAdmin = 'No longer admin';
  static const removeMember = 'Remove from group';
  static String removeTitle(String name) => 'Remove $name from the group?';
  static const removeText =
      'They no longer see anybody here. The invite link changes, so the old one stops working.';
  static const remove = 'Remove';
  static const memberGone = 'No longer in the group';
  static const editGroup = 'Change group';
  static const lastsUntil = 'How long it lasts';
  static const dayEarlier = 'One day less';
  static const dayLater = 'One day more';
  static const endGroup = 'End group for everyone';
  static String endTitle(String name) => 'End “$name” for everyone?';
  static const endText = 'Nobody sees each other any more. Everybody keeps their own recordings.';
  static String groupEnds(String night) => 'Until $night';
  static String groupError(String code) => switch (code) {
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
  static const liftTypes = {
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
  static const rideTime = 'Ride time';
  static String estimateSource(LiftEstimate e) => switch (e.source) {
    LiftEstimateSource.mine => e.samples == 1 ? 'from your ride' : 'from your ${e.samples} rides',
    LiftEstimateSource.group => 'from ${e.samples} rides of groups',
    LiftEstimateSource.mapData => 'from map data',
    LiftEstimateSource.guess => 'estimated from the type of lift',
  };
  static String rideTimeSource(LiftEstimate e) => 'Ride time ${estimateSource(e)}';
  static const heightProfile = 'Height profile';
  static String seats(int n) => '$n seats';
  static String persons(int n) => '$n persons';
  static const difficulties = {
    Difficulty.novice: 'Beginner',
    Difficulty.easy: 'Easy',
    Difficulty.intermediate: 'Medium',
    Difficulty.advanced: 'Hard',
    Difficulty.expert: 'Very hard',
    Difficulty.extreme: 'Extreme',
    Difficulty.freeride: 'Ski route',
    Difficulty.unknown: 'Not graded',
  };
  static const difficultyColors = {
    Difficulty.novice: 'Green',
    Difficulty.easy: 'Blue',
    Difficulty.intermediate: 'Red',
    Difficulty.advanced: 'Black',
  };
  static String pisteNumbers(List<String> refs) => 'Pistes ${refs.join(', ')}';
  static String pisteNumber(String ref) => 'Piste $ref';
  static const unnamedPiste = 'Piste without a name';
  static const steepnessAlong = 'Steepness from top to bottom';
  static const noProfile = 'No height data for this one.';

  // settings
  static const yourName = 'Your name';
  static const nameMissing = 'Type your name, so friends know who you are.';
  static const yourColor = 'Your colour';
  static String colorNumber(int n) => 'Colour $n';
  static const hardestPiste = 'Hardest piste you ski';
  static const hardestPisteText = 'Meeting points only use pistes up to this one.';
  static const appearance = 'Appearance';
  static const themes = {
    ThemeChoice.system: 'Phone',
    ThemeChoice.light: 'Light',
    ThemeChoice.dark: 'Dark',
  };
  static const units = 'Units';
  static const unitNames = {Units.metric: 'km, m', Units.imperial: 'mi, ft'};
  static const shareLiftTimes = 'Share lift ride times';
  static const shareLiftTimesText =
      'Sends “lift, 7:40 min” to your group’s server, without name or date. Makes arrival times better for all.';
  static const keepScreenOn = 'Keep screen on';
  static const keepScreenOnText = 'While recording. Uses clearly more battery.';
  static const reliability = 'Reliable recording';
  static const reliabilityOk = 'Everything is set.';
  static const about = 'About, licences and map data';
  static String version(String v) => 'Version $v';
  static const demoOn = 'Demo day on. Long-press the version again to end it.';
  static const demoOff = 'Demo day off.';
  static const demoBadge = 'Demo';

  // about
  static const aboutTitle = 'About';
  static const aboutText =
      'Ski Together is free, open source and without ads. Your days stay on this phone. Only a group you join sees where you are, and its server keeps nothing but your newest position.';
  static const aboutData = 'Map data';
  static const aboutLicenses = 'Open-source licences';
  static const dataSources = [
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
  ];
  static const linkFailed = 'The page could not be opened.';

  // first start
  static const welcome = 'Skiing alone or together?';
  static const solo = 'Just me';
  static const soloText = 'Record my runs and lifts';
  static const withFriends = 'With friends';
  static const withFriendsText = 'See each other on the map';
  static const friendsName = 'What do your friends call you?';

  // asked when Start is pressed
  static const askTitles = {
    RecordingIssue.locationPermission: 'Your location draws your track',
    RecordingIssue.preciseLocation: 'It needs your exact location',
    RecordingIssue.locationServiceOff: 'Location is switched off',
  };
  static const askTexts = {
    RecordingIssue.locationPermission:
        'It stays on this phone. Only a group you join sees where you are.',
    RecordingIssue.preciseLocation: 'With a rough one, a lift and a piste look the same.',
    RecordingIssue.locationServiceOff: 'Turn it on for this phone to record.',
  };
  static const keepTitle = 'Keep recording with the screen off';
  static const keepText =
      'Android likes to stop apps in your pocket. Allow this, so your day is complete.';
  static const prepareTitle = 'Get ready for the slopes';
  static const prepareText = 'Do this now, and keep your gloves on at the lift.';
  static const prepareSteps = {
    RecordingIssue.locationPermission: 'Location, to draw your track and find lifts and runs',
    RecordingIssue.preciseLocation: 'Exact location, to tell lifts and pistes apart',
    RecordingIssue.locationServiceOff: 'Location switched on',
    RecordingIssue.notificationPermission: 'A notification, so you see that it records',
    RecordingIssue.batteryOptimization: 'No battery limits, to go on with the screen off',
    RecordingIssue.backgroundLocation:
        'Location all the time, to go on if Android closes the app',
  };
  static const allow = 'Allow';

  // how it works
  static const howTitle = 'How it works';
  static const how = [
    (
      'What is recorded',
      'From Start to Stop, your phone stores where you are, about once a second. From that the app finds runs, lifts and breaks, and matches them to the ski map. Everything stays on this phone until you share or delete it.',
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
  static const howServer = 'Run your own server';
  static const howServerText =
      'The app and its server are open source. The server is one small program; the project page explains how to set it up.';
  static const howServerOpen = 'Open project page';
  static String offlineOffer(String area) => 'Save map of $area?';
  static String offlineOfferText(int mb) => 'Works offline, about $mb MB';
  static const offlineKeep = 'Save';
  static String offlineLoading(String area) => 'Saving map of $area';
  static String offlineFailed(String area) => 'Map of $area not saved';
  static const offlineFailedText = 'Try again with a better connection.';
  static const offlineTitle = 'Offline map';
  static String offlineKept(int mb, String date) => '$mb MB, saved $date';
  static String offlineKeepArea(String area, int mb) => 'Save map of $area, about $mb MB';
  static const offlineNowhere = 'Open the app at a ski area to save its map.';
  static const offlineContents = 'Roads, places, woods and water. Hill shading needs a connection.';
  static const refresh = 'Refresh';
  static const samsungTitle = 'On Samsung phones';
  static const samsungText =
      'If a day still ends early: open the battery settings of your phone and add Ski Together to the apps that never sleep.';
}
