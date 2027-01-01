// ignore_for_file: annotate_overrides
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../route/route_strings.dart';
import '../strings.dart';

/// German. Short and informal ("du"), with the words used in the Alps, and never
/// an article before the name of a lift or a person.
class TextsDe extends Texts {
  const TextsDe();

  // tabs
  String get tabTogether => 'Gemeinsam';
  String get tabDay => 'Mein Tag';
  String get tabHistory => 'Verlauf';

  // common
  String get cancel => 'Abbrechen';
  String get notNow => 'Nicht jetzt';
  String get continueOn => 'Weiter';
  String get save => 'Speichern';
  String get close => 'Schließen';
  String get done => 'Fertig';
  String get next => 'Weiter';
  String get back => 'Zurück';
  String get you => 'Du';
  String get youObject => 'dich';
  String get tryAgain => 'Nochmal versuchen';
  String get settings => 'Einstellungen';
  String get lessThanAMinute => 'unter 1 min';
  String get justNow => 'gerade eben';
  String ago(String span) => 'vor $span';
  String daysAgo(int n) => n == 1 ? 'vor 1 Tag' : 'vor $n Tagen';
  List<String> get months => const [
    'Januar',
    'Februar',
    'März',
    'April',
    'Mai',
    'Juni',
    'Juli',
    'August',
    'September',
    'Oktober',
    'November',
    'Dezember',
  ];
  String date(DateTime day, {required bool withYear}) =>
      '${weekdays[day.weekday - 1]}, ${day.day}. ${months[day.month - 1]}${withYear ? ' ${day.year}' : ''}';
  String get decimalPoint => ',';
  String listOf(List<String> names) => names.length < 2
      ? names.join()
      : '${names.sublist(0, names.length - 1).join(', ')} und ${names.last}';
  String get tonight => 'heute Nacht';
  String get tomorrowNight => 'morgen Nacht';
  String weekdayNight(int weekday) => '${weekdayNames[weekday - 1]}nacht';
  List<String> get weekdayNames => const [
    'Montag',
    'Dienstag',
    'Mittwoch',
    'Donnerstag',
    'Freitag',
    'Samstag',
    'Sonntag',
  ];
  List<String> get weekdays => const ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

  // recording
  String get start => 'Start';
  String get resume => 'Weiter';
  String get pause => 'Pause';
  String get stop => 'Stopp';
  String get stopTitle => 'Skitag beenden?';
  String get stopText => 'Er wird im Verlauf gespeichert. Du kannst jederzeit neu starten.';
  String get stopConfirm => 'Beenden und speichern';
  String get stopKeep => 'Weiter aufzeichnen';
  String get recording => 'Aufzeichnung läuft';
  String get paused => 'Pausiert';
  String pausedSince(String time) => 'Pausiert seit $time';
  String get pausedText => 'Gerade wird nichts aufgezeichnet.';
  String get saveFailed => 'Dein Tag kann nicht gespeichert werden';
  String get saveFailedText =>
      'Der Speicher des Handys ist wahrscheinlich voll. Lösche etwas, die App versucht es weiter.';
  String get noGps => 'Warte auf GPS';
  String recordingSince(String time) => 'Aufzeichnung seit $time';

  // problems with recording
  String get fix => 'Beheben';
  String get later => 'Später';
  Map<RecordingIssue, String> get issueTitles => const {
    RecordingIssue.locationPermission: 'Standort ist nicht erlaubt',
    RecordingIssue.preciseLocation: 'Nur ungefährer Standort erlaubt',
    RecordingIssue.locationServiceOff: 'Standort ist ausgeschaltet',
    RecordingIssue.notificationPermission: 'Benachrichtigungen sind aus',
    RecordingIssue.batteryOptimization: 'Akkusparen kann die Aufzeichnung stoppen',
    RecordingIssue.backgroundLocation: 'Standort ist nicht immer erlaubt',
    RecordingIssue.batterySaver: 'Energiesparmodus ist an',
  };
  String get notAllAllowed => 'Noch ist nicht alles erlaubt';
  Map<RecordingIssue, String> get issueTexts => const {
    RecordingIssue.locationPermission: 'Ohne deinen Standort kann nichts aufgezeichnet werden.',
    RecordingIssue.preciseLocation:
        'So lässt sich dein Tag nicht aufzeichnen. Der Standort liegt um Kilometer daneben.',
    RecordingIssue.locationServiceOff: 'Solange der Standort aus ist, wird nichts aufgezeichnet.',
    RecordingIssue.notificationPermission:
        'Du siehst weder, dass aufgezeichnet wird, noch einen neuen Treffpunkt.',
    RecordingIssue.batteryOptimization:
        'Bei ausgeschaltetem Display kann ein Teil deines Tages fehlen.',
    RecordingIssue.backgroundLocation:
        'Schließt dein Handy die App, geht die Aufzeichnung nicht von selbst weiter.',
    RecordingIssue.batterySaver: 'Im Energiesparmodus wird bei ausgeschaltetem Display nichts aufgezeichnet, und andere sehen dich nicht.',
  };

  // live numbers
  String get speed => 'Tempo';
  String get maxSpeed => 'Topspeed';
  String get avgSpeed => 'Schnitt';
  String get now => 'Jetzt';
  String get steepness => 'Steilheit';
  String get steepest => 'Am steilsten';
  String get average => 'Schnitt';
  String get altitude => 'Höhe';
  String get highest => 'Max. Höhe';
  String get lowest => 'Min. Höhe';
  String get skiDistance => 'Gefahren';
  String get liftDistance => 'Im Lift';
  String get totalDistance => 'Gesamt';
  String get descentLabel => 'Höhenmeter';
  String downBy(String height) => '$height runter';
  String upBy(String height) => '$height hoch';
  String get ascent => 'Bergauf';
  String get vertical => 'Höhenmeter';
  String get length => 'Länge';
  String get time => 'Zeit';
  String get skiing => 'Fahrzeit';
  String get lifts => 'Lifte';
  String get rest => 'Pause';
  String get skiDay => 'Skitag';
  String get runs => 'Abfahrten';
  String get topIn => 'Oben in';

  // my day
  String get dayIdleTitle => 'Bereit, wenn du es bist';
  String get dayIdleText =>
      'Drück am ersten Lift auf Start. Abfahrten, Lifte und Pausen werden von selbst erkannt, auch abseits der Piste.';
  String get dayTimeline => 'Dein Tag';
  String get dayEmpty => 'Hier erscheint gleich dein erster Lift oder deine erste Abfahrt.';
  String get showDay => 'Diesen Tag zeigen';
  String get breaks => 'Pausen';
  String get earlier => 'Früher';
  String get laterOn => 'Später';
  String get segmentRun => 'Abfahrt';
  String get segmentLift => 'Lift';
  String get segmentRest => 'Pause';
  String get segmentWait => 'Pause / Warten';
  String get offPiste => 'Abseits der Piste';

  // history
  String get historyEmptyTitle => 'Noch keine Skitage';
  String get historyEmptyText =>
      'Hier bleiben deine aufgezeichneten Tage, auf diesem Handy. Du kommst von einer anderen App oder einem anderen Handy? Speichere deine Tage dort als GPX oder als Backup und nimm sie mit.';
  String get importDays => 'Tage importieren';
  String season(int startYear) => 'Saison $startYear/${(startYear + 1) % 100}';
  String get allSeasons => 'Alle';
  String get bests => 'Bestwerte';
  String get bestDay => 'Meiste Höhenmeter';
  String get fastestRun => 'Schnellste Abfahrt';
  String get longestRun => 'Längste Abfahrt';
  String get steepestRun => 'Steilste Abfahrt';
  String get days => 'Tage';
  String dayCount(int n) => n == 1 ? '1 Tag' : '$n Tage';
  String runCount(int n) => n == 1 ? '1 Abfahrt' : '$n Abfahrten';
  String liftCount(int n) => n == 1 ? '1 Lift' : '$n Lifte';
  String get imported => 'Importiert';
  String get undoImport => 'Rückgängig';
  String get importReading => 'Deine Tage werden gelesen';
  String importProgress(int done, int total) => '$done von $total Dateien';
  String importDone(ImportResult r) {
    final fresh = r.imported + r.extended > 0;
    final known = r.duplicates;
    if (!fresh && known == 0) return 'In diesen Dateien sind keine Skitage.';
    if (!fresh) return known == 1 ? 'Dieser Tag war schon da.' : 'Alle $known waren schon da.';
    return '${[if (r.imported > 0) '${dayCount(r.imported)} hinzugefügt', if (r.extended > 0) '${dayCount(r.extended)} verlängert', if (known > 0) known == 1 ? '1 war schon da' : '$known waren schon da'].join(', ')}.';
  }

  String importUnreadable(List<String> files) {
    final more = files.length - 3;
    return 'Nicht lesbar: ${files.take(3).join(', ')}${more > 0 ? ' und $more weitere' : ''}';
  }

  String get importFailed =>
      'Die Dateien konnten nicht gelesen werden. Wähle GPX-Dateien oder ein Zip davon.';
  String get avgSkiSpeed => 'Schnitt beim Fahren';
  String get liftDistanceLong => 'Strecke im Lift';
  String get totalDistanceLong => 'Strecke gesamt';
  String get highestPoint => 'Höchster Punkt';
  String get lowestPoint => 'Tiefster Punkt';
  String get steepestPart => 'Steilste Stelle';
  String get avgSlope => 'Steilheit im Schnitt';
  String over(String length) => 'Über $length';
  String get rename => 'Umbenennen';
  String get renameTitle => 'Name dieses Tages';
  String get share => 'Als GPX teilen';
  String get notesTitle => 'Notiz und Fotos';
  String get noteTitle => 'Deine Notiz';
  String get noteAdd => 'Notiz schreiben';
  String get noteEdit => 'Notiz ändern';
  String get noteHint => 'Was war an dem Tag besonders?';
  String get photosAdd => 'Fotos hinzufügen';
  String get photosFailed => 'Die Fotos konnten nicht hinzugefügt werden. Versuch es nochmal.';
  String photo(int n, int all) => 'Foto $n von $all';
  String get photoDelete => 'Foto löschen';
  String get photoDeleted => 'Foto gelöscht';
  String get shareDay => 'Diesen Tag teilen';
  String get sharePicture => 'Bild teilen';
  String get shareFailed => 'Das Teilen hat nicht geklappt. Versuch es nochmal.';
  String get delete => 'Löschen';
  String get sessionMissing => 'Dieser Tag konnte nicht geöffnet werden.';
  String get more => 'Mehr';
  String get colorBySpeed => 'Tempo';
  String get colorBySteepness => 'Steilheit';
  String get chartTitle => 'Tagesverlauf';
  String get chartAltitude => 'Höhe';
  String get chartSpeed => 'Tempo';
  String get chartByDistance => 'Strecke';
  String get chartByTime => 'Zeit';
  String get fastRide => 'Schnellste Strecke';
  String get fastRideText =>
      'Ab 100 m ist es das Tempo im Schnitt. Tippe auf eine Zeile, um sie auf der Karte zu sehen.';
  String get wholeDay => 'Ganzer Tag';
  String get numbers => 'Zahlen';
  String get recordTime => 'Gesamtzeit';
  String get showOnMap => 'Auf der Karte zeigen';

  // a day in detail
  String get runsAndLifts => 'Abfahrten und Lifte';
  String get momentSlider => 'Zeitpunkt auf der Karte';
  String get largerMap => 'Größere Karte';
  String get smallerMap => 'Kleinere Karte';
  String get replayStart => 'Abspielen';
  String get replayPause => 'Pause';
  String get replaySpeed => 'Tempo beim Abspielen';
  String get runParts => 'Pisten dieser Abfahrt';
  String partSteepness(String average, String steepest) => '$average steil, bis $steepest';
  String upTo(String speed) => 'max. $speed';
  String onAverage(String speed) => 'Schnitt $speed';

  // map
  String get locateMe => 'Zu meinem Standort';
  String get search => 'Karte durchsuchen';
  String get searchHint => 'Lift, Piste, Hütte';
  String get searchClear => 'Löschen';
  String get searchNothing => 'Auf deiner Skikarte gibt es nichts mit diesem Namen.';
  Map<FindKind, String> get findKinds => const {
    FindKind.hut: 'Hütten',
    FindKind.toilets: 'WCs',
    FindKind.lift: 'Lifte',
    FindKind.piste: 'Pisten',
    FindKind.own: 'Mein Ort',
  };
  String get fitAll => 'Alle zeigen';
  String get layers => 'Kartenansicht';
  String get colorPistes => 'Pisten färben nach';
  String get byDifficulty => 'Schwierigkeit';
  String get bySteepness => 'Steilheit';
  String get fadeHarder => 'Pisten blasser zeigen, die mir zu schwer sind';
  String get showSkiRoutes => 'Skirouten';
  String get steepnessNote => 'Steilheit der Piste, sagt nichts über Lawinen.';
  String get steepnessColorsTitle => 'Farben für die Steilheit';
  Map<SteepnessColors, String> get steepnessColors => const {
    SteepnessColors.greenToRed: 'Grün bis Rot',
    SteepnessColors.blueToRed: 'Blau bis Rot, auch bei Rot-Grün-Schwäche',
    SteepnessColors.yellowToViolet: 'Gelb bis Violett',
    SteepnessColors.blues: 'Blautöne',
    SteepnessColors.grayToRed: 'Nur Steiles in Rot',
  };
  String get noPosition =>
      'Dein Standort ist noch nicht bekannt. Geh ins Freie oder warte einen Moment.';
  String get mapOffline => 'Keine Verbindung. Lifte und Pisten sind vom letzten Mal.';
  String get mapMissing => 'Keine Verbindung. Lifte und Pisten fehlen noch.';
  String get mapLoading => 'Lifte und Pisten werden geladen';

  // friends
  String get pausedSharing => 'Standort verborgen';
  String sittingOut(String since) => 'Fährt seit $since nicht mit';
  String get noPositionYet => 'Noch kein Standort';
  // A lift without a name is called by its type: "Sessellift".
  String onLift(String name) => liftTypes.containsValue(name) ? onALift : 'Im Lift $name';
  String get onALift => 'Im Lift';
  String skiingOn(String name) => 'Fährt $name';
  String get skiingOff => 'Fährt abseits der Piste';
  String get takingBreak => 'Macht Pause';
  String takingBreakSince(String min) => 'Macht seit $min Pause';
  String seen(String ago) => 'Zuletzt gesehen $ago';
  String at(String name, String time) => '$name um $time';
  String since(String name, String time) => '$name seit $time';
  String get distance => 'Entfernung';
  String get lastPlace => 'Letzter bekannter Ort';
  String ifTheyStayOn(String piste) => 'Falls weiter auf $piste';
  String get ifTheyGoOn => 'Falls es bald weitergeht';
  String get ifTheyTurnOff => 'Falls vorher abgebogen';
  String get meetThere => 'Dort treffen';
  String get toTheTop => 'bis oben';
  String get toTheBottom => 'bis unten';
  String probablyAt(String place) => 'Vermutlich hier: $place';
  String standingOnLift(String name) => '${onLift(name)}, steht';
  String stoppedOn(String piste) => 'Steht auf $piste';
  String estimatedSince(String ago) => 'Zuletzt gesehen $ago, geschätzt';
  String lastSeen(String ago) => 'Zuletzt gesehen $ago';
  String lastSeenOn(String ago, String on) => 'Zuletzt gesehen $ago: $on';
  String lastSeenBattery(String ago, int percent) =>
      'Zuletzt gesehen $ago, Akku war bei $percent\u00A0%';
  @override
  String lastSeenBatterySaver(String ago) => 'Zuletzt gesehen $ago, Energiesparmodus ist an';
  @override
  String get silentGuess => 'Vielleicht kein Empfang, oder der Energiesparmodus ist an.';
  String get possibleAccident => 'Möglicher Unfall';
  String get possibleAccidentText =>
      'Das Handy hat beim Fahren einen harten Stoß gespürt und sich seitdem nicht bewegt. Ruf vielleicht kurz an.';
  String away(String distance) => '$distance weg';
  String lowBattery(int percent) => 'Akku $percent\u00A0%';
  String get youNotSharing => 'Drück auf Start, damit andere dich sehen';
  String get youNotSharingPaused => 'Pausiert. Andere sehen, wo du angehalten hast.';
  String get showMe => 'Mich zeigen';
  String headCount(int n) => n == 1 ? 'Nur du' : '$n Leute';
  String get youPaused => 'Niemand sieht, wo du bist.';
  String get youSitOut => 'Du setzt gerade aus. Die anderen planen ohne dich.';
  String get joinInAgain => 'Mitfahren';
  String get alone => 'Noch niemand hier. Lade deine Freunde ein.';
  String offline(String ago) => 'Keine Verbindung. Letzter Stand $ago.';
  String get connecting => 'Verbinde';

  // meeting
  String get whereToMeet => 'Wo treffen wir uns?';
  String get meetHere => 'Hier treffen';
  @override
  String get whoIsHere => 'An dieser Stelle';
  String get meetTitle => 'Gute Treffpunkte';
  String get meetNote => 'Die Zeiten sind geschätzt, für die Pisten, die alle jeweils fahren.';
  String meetShortWay(int people) => 'Für $people von euch nur ein kurzer Weg';
  String get meetSearching => 'Suche Orte, die alle erreichen';
  String liftTop(String lift) => 'Bergstation $lift';
  String liftBottom(String lift) => 'Talstation $lift';
  String pisteBottom(String piste) => 'Ende von $piste';
  String pistesMeet(String one, String other) => 'Wo $one auf $other trifft';
  String get meetHereTitle => 'Hier treffen?';
  String meetWithout(List<String> names) => 'Ohne ${listOf(names)}: kein aktueller Standort.';
  @override
  String myPlaceOld(String ago) => 'Dein Standort wurde $ago bestimmt.';
  String get meetWho => 'Wer kommt?';
  String get meetTooFew => 'Wähle mindestens zwei Leute.';
  String meetHardPiste(
    String name,
    String distance,
    Difficulty hardest, {
    required bool ungroomed,
  }) => '$name muss $distance auf ${pisteKind(hardest, ungroomed: ungroomed)} fahren.';
  String meetHardPisteYou(String distance, Difficulty hardest, {required bool ungroomed}) =>
      'Du musst $distance auf ${pisteKind(hardest, ungroomed: ungroomed)} fahren.';
  String meetNeedsLift(String name) => '$name braucht einen Lift, der vielleicht schon zu ist.';
  String get meetNeedsLiftYou => 'Du brauchst einen Lift, der vielleicht schon zu ist.';
  String get meetNeedLift => 'Manche brauchen einen Lift, der vielleicht schon zu ist.';
  String get meetTimes => 'So lange dauert es';
  String get meetMoved => 'Treffpunkt gesetzt.';
  String meetReplaceTitle(String old) => '„$old“ ersetzen?';
  String meetReplaceText(String place) => 'Der Treffpunkt ist dann „$place“.';
  String get meetReplace => 'Ersetzen';
  String get meetKeep => 'Behalten';
  String youSki(Difficulty hardest) => 'Du fährst höchstens ${_color(hardest)} Pisten';
  String get change => 'Ändern';
  String get meetNone =>
      'Kein Ort gefunden, den alle erreichen. Halte einen Punkt auf der Karte gedrückt, um selbst einen zu wählen.';
  String get meetAnywhere => 'Überall';
  String get meetRestaurants => 'Restaurants';
  String get meetNoRestaurant => 'Kein Restaurant auf der Karte, das ihr erreichen könnt.';
  String get meetPoint => 'Treffpunkt';
  String meetBy(String name) => 'Festgelegt von $name';
  String get meetByYou => 'Von dir festgelegt';
  String get meetClear => 'Entfernen';
  String get meetOwnName => 'Name des Ortes';
  String meetWait(String time) => 'Längste Wartezeit $time';
  Map<PlaceKind, String> get placeKinds => const {
    PlaceKind.hut: 'Hütte',
    PlaceKind.restaurant: 'Restaurant',
    PlaceKind.cafe: 'Café',
    PlaceKind.bar: 'Bar',
    PlaceKind.toilets: 'WC',
  };
  String placeAway(String time) => '$time von hier';
  String get placeHere => 'Du bist hier';
  String noWay(OutOfReach why) => switch (why) {
    OutOfReach.startOffMap => 'Du bist zu weit weg von den Liften und Pisten auf deiner Karte',
    OutOfReach.goalOffMap =>
      'Dieser Ort ist zu weit weg von den Liften und Pisten auf deiner Karte',
    OutOfReach.notConnected => 'Von hier führt kein Lift und keine Piste dorthin',
  };
  String get alreadyThere => 'Da';
  String get noRoute => 'Kein Weg gefunden';

  // groups
  String get noGroupTitle => 'Mit Freunden fahren';
  String get noGroupText => 'Seht euch gegenseitig auf der Karte.';
  String lostGroupTitle(String name) => 'Du bist nicht mehr in „$name“';
  String groupOverTitle(String name) => '„$name“ ist zu Ende';
  String get groupOverText => 'Niemand sieht dich mehr.';
  String get lostGroupText =>
      'Die Gruppe ist zu Ende oder ein Admin hat dich entfernt. Dort sieht dich niemand mehr.';
  String get createGroup => 'Gruppe erstellen';
  String get joinGroup => 'Gruppe beitreten';
  String get invite => 'Einladen';
  String get inviteTitle => 'Freunde einladen';
  String get inviteText => 'Schick den Link oder lass den Code scannen.';
  String get inviteShare => 'Einladung senden';
  String inviteMessage(String link) => 'Fahr heute mit mir Ski: $link';
  String get inviteCopy => 'Link kopieren';
  String get copied => 'Link kopiert.';
  String get groupName => 'Name der Gruppe';
  String groupOf(String name) => 'Gruppe von $name';
  String get otherServer => 'Anderen Server verwenden';
  String get server => 'Server';
  String get serverHelp => 'Dein eigener Server oder der von Freunden.';
  String get serverInvalid => 'Gib eine Adresse wie ski.example.org ein.';
  String serverFound(String name) => 'Verbunden mit $name';
  String get createCode => 'Code für neue Gruppen';
  String get createCodeHelp =>
      'Dieser Server verlangt einen Code. Du bekommst ihn von der Person, die ihn betreibt.';
  String get duration => 'Wie lange';
  String get durationToday => 'Heute';
  String get durationTomorrow => 'Morgen';
  String durationDays(int n) => '$n Tage';
  String groupLasts(String night) => 'Bis $night. Danach endet die Gruppe von selbst.';
  String get joinScan => 'QR-Code scannen';
  String get joinOr => 'oder';
  String get joinPaste => 'Einladungslink einfügen';
  String get joinInvalid =>
      'Das ist kein Einladungslink. Lass dir den Link oder QR-Code nochmal geben.';
  String get scanText => 'Halte die Kamera auf den QR-Code auf dem anderen Handy.';
  String get scanDenied =>
      'Die Kamera ist nicht erlaubt. Erlaube sie in den Einstellungen des Handys oder füge den Link ein.';
  String joinNamed(String group) => '„$group“ beitreten?';
  String get joinConfirmTitle => 'Dieser Gruppe beitreten?';
  String get inviteOver => 'Diese Einladung gilt nicht mehr';
  String get inviteOverText => 'Bitte deine Freunde um eine neue.';
  String joinConfirmText(int members, String night) =>
      '${members == 1 ? '1 Person' : '$members Leute'}, bis $night';
  String get joinConfirmNote => 'Sie sehen, wo du bist, während du aufzeichnest.';
  String joinLeavesOld(String name) => 'Du verlässt dafür „$name“.';
  String get join => 'Beitreten';
  String get leaveGroup => 'Gruppe verlassen';
  String get leaveTitle => 'Diese Gruppe verlassen?';
  String get leaveText =>
      'Dein Standort wird vom Server gelöscht. Deine Aufzeichnung läuft weiter.';
  String get leave => 'Verlassen';
  String get sitOut => 'Eine Weile aussetzen';
  String get sitOutText => 'Treffpunkte werden ohne dich geplant. Auf der Karte bleibst du.';
  String get hideMe => 'Meinen Standort verbergen';
  String get hideMeText => 'Niemand sieht, wo du bist. Die Aufzeichnung läuft weiter.';
  String get admin => 'Admin';
  String get follower => 'Schaut im Browser zu';
  String get leaveOut => 'Vorerst nicht einplanen';
  String get leaveOutText =>
      'Treffpunkte werden ohne diese Person geplant. Auf der Karte bleibt sie.';
  String get countIn => 'Wieder einplanen';
  String get countInText => 'Treffpunkte werden wieder mit dieser Person geplant.';
  String get makeAdmin => 'Zum Admin machen';
  String get dropAdmin => 'Nicht mehr Admin';
  String get removeMember => 'Aus der Gruppe entfernen';
  String removeTitle(String name) => '$name aus der Gruppe entfernen?';
  String get removeText =>
      'Diese Person sieht hier dann niemanden mehr. Der Einladungslink ändert sich, der alte gilt nicht mehr.';
  String get remove => 'Entfernen';
  String get memberGone => 'Nicht mehr in der Gruppe';
  String get editGroup => 'Gruppe ändern';
  String get lastsUntil => 'Wie lange sie dauert';
  String get dayEarlier => 'Einen Tag weniger';
  String get dayLater => 'Einen Tag mehr';
  String get endGroup => 'Gruppe für alle beenden';
  String endTitle(String name) => '„$name“ für alle beenden?';
  String get endText =>
      'Danach seht ihr euch nicht mehr. Alle behalten ihre eigenen Aufzeichnungen.';
  String groupEnds(String night) => 'Bis $night';
  String groupError(String code) => switch (code) {
    'offline' => 'Keine Verbindung. Prüf deinen Empfang und versuch es nochmal.',
    'not_a_server' => 'Unter dieser Adresse ist kein Gruppenserver. Prüf die Schreibweise.',
    'incompatible' =>
      'Auf diesem Server läuft eine andere Version. Aktualisiere die App oder den Server.',
    'wrong_create_code' => 'Der Code ist falsch. Frag die Person, die den Server betreibt.',
    'not_found' => 'Diese Gruppe gibt es nicht mehr. Lass dich neu einladen.',
    'group_full' => 'Diese Gruppe ist voll.',
    'too_many_requests' => 'Zu viele Versuche. Warte eine Minute und versuch es nochmal.',
    'member_gone' => 'Diese Person hat die Gruppe schon verlassen.',
    'not_admin' => 'Das kann nur ein Admin der Gruppe.',
    'unauthorized' => 'Du bist nicht mehr in dieser Gruppe. Tritt mit einer Einladung neu bei.',
    'bad_request' => 'Der Server hat das nicht angenommen. Prüf deine Eingabe.',
    _ => 'Der Server hat ein Problem. Versuch es gleich nochmal.',
  };

  // lifts and pistes
  Map<LiftType, String> get liftTypes => const {
    LiftType.chairLift: 'Sessellift',
    LiftType.gondola: 'Gondelbahn',
    LiftType.cableCar: 'Seilbahn',
    LiftType.mixedLift: 'Sessel- und Gondelbahn',
    LiftType.funicular: 'Standseilbahn',
    LiftType.railway: 'Zug',
    LiftType.dragLift: 'Schlepplift',
    LiftType.tBar: 'Bügellift',
    LiftType.jBar: 'Bügellift',
    LiftType.platter: 'Tellerlift',
    LiftType.ropeTow: 'Seillift',
    LiftType.magicCarpet: 'Förderband',
    LiftType.other: 'Lift',
  };
  String get rideTime => 'Fahrzeit';
  String estimateSource(LiftEstimate e) => switch (e.source) {
    LiftEstimateSource.mine =>
      e.samples == 1 ? 'aus deiner Fahrt' : 'aus deinen ${e.samples} Fahrten',
    LiftEstimateSource.group => 'aus ${e.samples} Fahrten von Gruppen',
    LiftEstimateSource.mapData => 'aus Kartendaten',
    LiftEstimateSource.guess => 'geschätzt nach Art des Lifts',
  };
  String rideTimeSource(LiftEstimate e) => 'Fahrzeit ${estimateSource(e)}';
  String get heightProfile => 'Höhenprofil';
  String seats(int n) => '$n Sitze';
  String persons(int n) => '$n Personen';
  Map<Difficulty, String> get difficulties => const {
    Difficulty.novice: 'Anfänger',
    Difficulty.easy: 'Leicht',
    Difficulty.intermediate: 'Mittel',
    Difficulty.advanced: 'Schwer',
    Difficulty.expert: 'Sehr schwer',
    Difficulty.extreme: 'Extrem',
    Difficulty.freeride: 'Skiroute',
    Difficulty.unknown: 'Nicht eingestuft',
  };
  Map<Difficulty, String> get difficultyColors => const {
    Difficulty.novice: 'Grün',
    Difficulty.easy: 'Blau',
    Difficulty.intermediate: 'Rot',
    Difficulty.advanced: 'Schwarz',
  };

  /// After "auf".
  @override
  String get simpleMode => 'Einfacher Modus';
  @override
  String get simpleModeText => 'Einfach heißt: nur Höchsttempo und Strecke.';
  @override
  String get showEverything => 'Alles';
  @override
  String get whatIsShown => 'Was angezeigt wird';
  @override
  String get chooseShown => 'Anzeige auswählen';
  @override
  String get shownOffer => 'Zu viele Zahlen? Anzeige auswählen';
  @override
  String get shownHint => 'Halte den Finger auf etwas, um es auszublenden';
  @override
  String get shownKept => 'Oder wähle hier. Aufgezeichnet wird trotzdem alles.';
  @override
  String hidePart(String part) => '„$part“ ausblenden';
  @override
  String partHidden(String part) =>
      '„$part“ ist ausgeblendet. In den Einstellungen holst du es zurück.';
  @override
  String get shownDescent => 'Höhenmeter, Abfahrten und Lifte';
  @override
  String get shownOnMap => 'Zahlen über der Karte';
  @override
  String get slopeInPercent => 'Steilheit in Prozent';
  @override
  String get slopeInPercentText => '45° sind 100 %';
  @override
  String pisteKind(Difficulty d, {required bool ungroomed}) => switch (d) {
    Difficulty.novice => 'grüner Piste',
    Difficulty.easy => 'blauer Piste',
    Difficulty.intermediate => 'roter Piste',
    Difficulty.advanced => 'schwarzer Piste',
    Difficulty.expert => 'sehr schwerer Piste',
    Difficulty.extreme => 'extrem schwerer Piste',
    Difficulty.freeride when ungroomed => 'nicht präparierter Skiroute',
    Difficulty.freeride => 'eventuell nicht präparierter Skiroute',
    Difficulty.unknown => 'nicht eingestufter Piste',
  };

  /// "rote", as in "rote Pisten".
  static String _color(Difficulty d) => switch (d) {
    Difficulty.novice => 'grüne',
    Difficulty.easy => 'blaue',
    Difficulty.intermediate => 'rote',
    _ => 'schwarze',
  };
  String pisteNumbers(List<String> refs) => 'Pisten ${refs.join(', ')}';
  String pisteNumber(String ref) => 'Piste $ref';
  String get unnamedPiste => 'Piste ohne Namen';
  String junction(String pistes) => pistes.isEmpty ? 'Kreuzung' : 'Kreuzung $pistes';
  String get spot => 'Ort auf der Karte';
  String get steepnessAlong => 'Steilheit von oben nach unten';
  String get noProfile => 'Hierfür gibt es keine Höhendaten.';

  // settings
  String get yourName => 'Dein Name';
  String get nameMissing => 'Gib deinen Namen ein, damit andere dich erkennen.';
  String get yourColor => 'Deine Farbe';
  String colorNumber(int n) => 'Farbe $n';
  String get hardestPiste => 'Schwerste Piste, die du fährst';
  String get hardestPisteText =>
      'Auf schwerere Pisten führen Routen und Treffpunkte nur, wenn es keinen anderen Weg gibt.';
  String get askHardest => 'Was fährst du gerne?';
  String get askHardestText => 'Für Routen und Treffpunkte. Du kannst es später ändern.';
  String upToPiste(Difficulty hardest) => 'Bis ${difficultyColors[hardest]}';
  String get appearance => 'Aussehen';
  Map<ThemeChoice, String> get themes => const {
    ThemeChoice.system: 'Handy',
    ThemeChoice.light: 'Hell',
    ThemeChoice.dark: 'Dunkel',
  };
  String get language => 'Sprache';
  String get languageOfPhone => 'Wie auf dem Handy';
  String get units => 'Einheiten';
  String get shareLiftTimes => 'Liftzeiten teilen';
  String get shareLiftTimesText =>
      'Sendet „Lift, 7:40 min“ an den Server deiner Gruppe, ohne Name oder Datum. Das macht Ankunftszeiten für alle besser.';
  String get joinShortBreaks => 'Kurze Pausen zählen zur Abfahrt';
  String get joinShortBreaksText =>
      'Pausen bis 5 Minuten gehören zur Abfahrt davor. Längen und Geschwindigkeiten bleiben gleich.';
  String get keepScreenOn => 'Display anlassen';
  String get keepScreenOnText => 'Während der Aufzeichnung. Braucht deutlich mehr Akku.';
  String get reliability => 'Zuverlässig aufzeichnen';
  String get reliabilityOk => 'Alles ist eingestellt.';
  String get about => 'Über die App, Lizenzen, Kartendaten';
  String version(String v) => 'Version $v';
  String get demoOn => 'Demo-Tag läuft. Halte die Version nochmal gedrückt, um ihn zu beenden.';
  String get demoOff => 'Demo-Tag beendet.';

  // about
  String get aboutTitle => 'Über die App';
  String get aboutText =>
      'Ski Together ist kostenlos, quelloffen und ohne Werbung. Deine Tage bleiben auf diesem Handy und in seiner eigenen Sicherung. Nur eine Gruppe, der du beitrittst, sieht, wo du bist, und ihr Server speichert keine Spur deines Tages.';
  String get aboutData => 'Kartendaten';
  String get aboutLicenses => 'Open-Source-Lizenzen';
  List<(String, String, String)> get dataSources => const [
    (
      'OpenStreetMap-Mitwirkende',
      'Lifte, Pisten und Karte, ODbL',
      'https://www.openstreetmap.org/copyright',
    ),
    ('OpenSkiMap', 'Aufbereitete Skidaten, ODbL', 'https://openskimap.org'),
    ('OpenFreeMap und OpenMapTiles', 'Hintergrundkarte', 'https://openfreemap.org'),
    (
      'Terrain Tiles',
      'Höhen von Mapzen, SRTM, EU-DEM und anderen',
      'https://github.com/tilezen/joerd/blob/master/docs/attribution.md',
    ),
    (
      'Mapterhorn',
      'Geländehöhen für die Steilheit, aus offenen Daten vieler Länder',
      'https://mapterhorn.com/attribution',
    ),
  ];
  String get linkFailed => 'Die Seite konnte nicht geöffnet werden.';

  // first start
  String get welcome => 'Fährst du allein oder mit anderen?';
  String get solo => 'Nur ich';
  String get soloText => 'Meine Abfahrten und Lifte aufzeichnen';
  String get withFriends => 'Mit Freunden';
  String get withFriendsText => 'Euch gegenseitig auf der Karte sehen';
  String get friendsName => 'Wie nennen dich deine Freunde?';

  // asked when Start is pressed
  Map<RecordingIssue, String> get askTitles => const {
    RecordingIssue.locationPermission: 'Dein Standort zeichnet deine Spur',
    RecordingIssue.preciseLocation: 'Dafür braucht es den genauen Standort',
    RecordingIssue.locationServiceOff: 'Standort ist ausgeschaltet',
  };
  Map<RecordingIssue, String> get askTexts => const {
    RecordingIssue.locationPermission:
        'Nur du siehst ihn, und eine Gruppe, wenn du einer beitrittst.',
    RecordingIssue.preciseLocation:
        'Der ungefähre liegt um Kilometer daneben, damit lässt sich dein Tag nicht aufzeichnen.',
    RecordingIssue.locationServiceOff: 'Schalte ihn für dieses Handy ein, um aufzuzeichnen.',
  };
  String get keepTitle => 'Auch bei ausgeschaltetem Display aufzeichnen';
  String get keepText =>
      'Handys stoppen gern Apps in der Tasche. Erlaube das, damit dein Tag vollständig wird.';
  String get prepareTitle => 'Mach dich bereit für die Piste';
  String get prepareText => 'Erledige das jetzt, dann bleiben am Lift die Handschuhe an.';
  Map<RecordingIssue, String> get prepareSteps => const {
    RecordingIssue.locationPermission:
        'Standort, um deine Spur zu zeichnen und Lifte und Abfahrten zu erkennen',
    RecordingIssue.preciseLocation: 'Genauer Standort, um Lifte und Pisten zu unterscheiden',
    RecordingIssue.locationServiceOff: 'Standort eingeschaltet',
    RecordingIssue.notificationPermission:
        'Benachrichtigungen, damit du siehst, ob aufgezeichnet wird',
    RecordingIssue.batteryOptimization:
        'Keine Akkubeschränkung, damit es bei ausgeschaltetem Display weitergeht',
    RecordingIssue.backgroundLocation:
        'Standort immer, damit es weitergeht, falls dein Handy die App schließt',
    RecordingIssue.batterySaver:
        'Energiesparmodus aus, damit es bei ausgeschaltetem Display weitergeht',
  };
  String get allow => 'Erlauben';

  // how it works
  String get howTitle => 'So funktioniert es';
  List<(String, String)> get how => const [
    (
      'Was aufgezeichnet wird',
      'Von Start bis Stopp speichert dein Handy etwa jede Sekunde, wo du bist. Daraus erkennt die App Abfahrten, Lifte und Pausen und ordnet sie der Skikarte zu. Alles bleibt auf diesem Handy, bis du es teilst oder löschst. Ist die Sicherung von Android eingeschaltet, bringt sie deine Tage auf dein nächstes Handy, aber keine Fotos und keine Gruppe.',
    ),
    (
      'Wer dich sieht',
      'Niemand, außer du trittst einer Gruppe bei. Dann sieht die Gruppe deinen neuesten Standort, solange du aufzeichnest. Der Server speichert keine Spur deines Tages und vergisst die Gruppe, wenn sie endet. Du kannst dich jederzeit verbergen.',
    ),
    (
      'Ohne Empfang',
      'Zum Aufzeichnen brauchst du kein Internet. Deine Freunde erscheinen dort, wo sie zuletzt waren, und sie sehen dich wieder, sobald du Empfang hast.',
    ),
    (
      'Ankunftszeiten',
      'Die Zeiten kommen zuerst aus deinen eigenen Liftfahrten, dann aus denen von Gruppen, dann aus Kartendaten. Geteilt werden nur der Lift und seine Fahrzeit, ohne deinen Namen. Das kannst du ausschalten.',
    ),
    (
      'Steilheit',
      'Sie kommt aus Geländehöhen und deiner eigenen Spur. Sie sagt nichts über Lawinengefahr.',
    ),
  ];
  String get howServer => 'Eigener Server';
  String get howServerText =>
      'Die App und ihr Server sind quelloffen. Der Server ist ein kleines Programm. Wie du ihn einrichtest, steht auf der Projektseite.';
  String get howServerOpen => 'Projektseite öffnen';
  String offlineOffer(String area) => 'Karte von $area speichern?';
  String offlineOfferText(int mb) => 'Geht ohne Empfang, etwa $mb\u00A0MB';
  String get offlineKeep => 'Speichern';
  String offlineLoading(String area) => 'Karte von $area wird gespeichert';
  String offlineFailed(String area) => 'Karte von $area nicht gespeichert';
  String get offlineFailedText => 'Versuch es mit besserer Verbindung nochmal.';
  String get offlineFullText => 'Der Speicher deines Handys ist voll. Mach erst etwas Platz.';
  String get offlineTitle => 'Offline-Karte';
  String offlineKept(int mb, String date) => '$mb\u00A0MB, gespeichert am $date';
  String offlineKeepArea(String area, int mb) => 'Karte von $area speichern, $mb\u00A0MB';
  String get offlineNowhere => 'Öffne die App in einem Skigebiet, um seine Karte zu speichern.';
  String get offlineContents =>
      'Straßen, Orte, Wald und Wasser. Das Geländerelief braucht Empfang.';
  String get refresh => 'Aktualisieren';
  String get samsungTitle => 'Auf Samsung-Handys';
  String get samsungText =>
      'Falls ein Tag trotzdem zu früh endet: Öffne die Akku-Einstellungen deines Handys und setze Ski Together auf die Liste der Apps, die nie in den Standby gehen.';

  // piste map
  @override
  String get pisteMap => 'Pistenplan';
  @override
  String get normalMap => 'Normale Karte';
  @override
  String pisteMapOf(String name) => 'Pistenplan von $name';
  @override
  String pisteMapText(String host, int mb) =>
      'Kommt direkt von $host, etwa $mb\u00A0MB. Danach geht er auch ohne Empfang.';
  @override
  String get pisteMapLoad => 'Herunterladen';
  @override
  String get pisteMapLoading => 'Wird geladen';
  @override
  String get pisteMapPreparing => 'Wird vorbereitet';
  @override
  String get pisteMapMoved =>
      'Auf der Website des Skigebiets liegt er nicht mehr an dieser Adresse.';
  @override
  String get pisteMapPage => 'Seite des Skigebiets öffnen';
  @override
  String get pisteMapUnreadable =>
      'Dieses Handy konnte die Datei nicht öffnen. Die normale Karte funktioniert wie bisher.';
  @override
  String get pisteMapNew => 'Dieser Pistenplan ist neu. Standorte zeigt er noch nicht.';
  @override
  String pisteMapMissing(String names) => 'Nicht auf diesem Plan: $names';
  @override
  String pisteMapCredits(String owner) => 'Pistenplan © $owner · Positionen © OpenStreetMap';
  @override
  String get pisteMapNotHere => 'Du bist nicht auf diesem Pistenplan.';
  @override
  String get pisteMapHold => 'Halte einen Lift oder eine Piste gedrückt.';
  @override
  String get pisteMapRough =>
      'Er ist gemalt, nicht maßstäblich: Standorte darauf stimmen nur ungefähr.';

  // notifications
  String get noticeChannel => 'Aufzeichnung';
  String get noticeChannelText => 'Erscheint, während ein Skitag aufgezeichnet wird';
  String get noticePaused => 'Aufzeichnung pausiert';
  String get noticeNoGps => 'Aufzeichnung läuft, warte auf GPS';
  String get noticeNotRecording => 'Es wird nichts aufgezeichnet';
  @override
  String get noticeBatterySaverText =>
      'Bei ausgeschaltetem Display wird nichts aufgezeichnet, und andere sehen dich nicht. Tippe, um ihn auszuschalten.';
  @override
  String get noticeBatterySaverChannel => 'Energiesparmodus';
  String get noticeSaveFailed => 'Speichern geht nicht: Speicher freigeben';
  String get noticeStart => 'Dein Skitag wird laufend gespeichert';
  String noticeToTheTop(int minutes) => '~$minutes min bis oben';
  String get noticeAlmostUp => 'Gleich oben';
  String get noticeInterrupted => 'Aufzeichnung unterbrochen';
  String get noticeInterruptedText =>
      'Dein Handy hat die App gestoppt. Tippe hier, um deinen Tag fortzusetzen.';
  String get noticeInterruptedChannel => 'Aufzeichnung unterbrochen';
  String get noticeStillPaused => 'Noch pausiert. Weiter aufzeichnen?';
  String get noticeStillPausedText => 'Du bist wieder unterwegs.';
  String get noticeStillPausedChannel => 'Aufzeichnung noch pausiert';
  String get noticeSaved => 'Dein Tag ist gespeichert';
  String get noticeSavedText => 'Die Aufzeichnung wurde von selbst beendet.';
  String get noticeSavedChannel => 'Tag gespeichert';

  // changing a day
  String get edit => 'Bearbeiten';
  String get cutTitle => 'Kürzen';
  String get cutText =>
      'Was du abschneidest, bleibt auf dem Handy. Hier kannst du es jederzeit zurückholen.';
  String get cutStart => 'Anfang';
  String get cutEnd => 'Ende';
  String get cutWhole => 'Ganze Aufzeichnung';
  String get minuteEarlier => 'eine Minute früher';
  String get minuteLater => 'eine Minute später';
  String get splitTitle => 'In zwei teilen';
  String get splitText => 'Daraus werden zwei Tage mit eigenen Zahlen.';
  String get splitAt => 'Zweiter Teil ab';
  String get splitSave => 'Hier teilen';
  String get joinTitle => 'Zusammenfügen';
  String get joinText => 'Welche Aufzeichnung dieses Tages gehört dazu?';
  String get undo => 'Rückgängig';
  String get dayCut => 'Gespeichert';
  String get daySplit => 'Das sind jetzt zwei Tage';
  String get dayJoined => 'Das ist jetzt ein Tag';
  String get dayDeleted => 'Tag gelöscht';
  String get binTitle => 'Zuletzt gelöscht';
  String binText(int days) =>
      'Gelöschte Tage bleiben $days Tage hier. Danach sind sie endgültig weg.';
  String keptUntil(String date) => 'Bleibt bis $date';
  String get bringBack => 'Wiederherstellen';
  String get dayBack => 'Der Tag ist wieder da';
  String get deleteForGood => 'Endgültig löschen';
  String get deleteForGoodTitle => 'Diesen Tag endgültig löschen?';
  String get editFailed => 'Das hat nicht geklappt. Es wurde nichts geändert.';

  // backup
  String get backupTitle => 'Backup';
  String get backupNever => 'Noch kein Backup';
  String backupSaved(String date) => 'Letztes Backup: $date';
  String get backupText =>
      'Alle Tage mit ihren Fotos, deine Einstellungen und Routen in einer Datei. Speichere sie, wo du willst. Beim Wiederherstellen geht kein Tag verloren.';
  String get backupSave => 'Backup speichern';
  String get backupRestore => 'Backup wiederherstellen';
  String get gpxSaveAll => 'Alle Tage als GPX speichern';
  String get backupDone => 'Backup gespeichert.';
  String get gpxSaved => 'Tage als GPX gespeichert.';
  String get backupFailed => 'Das hat nicht geklappt. Ist genug Speicher frei?';
  String get backupTooNew =>
      'Dieses Backup ist von einer neueren Version. Aktualisiere zuerst die App.';

  String noticeMeet(String? by, String? place, {required bool moved}) => switch ((by, place)) {
    (null, null) => moved ? 'Der Treffpunkt wurde verlegt' : 'Neuer Treffpunkt',
    (null, _) => moved ? 'Neuer Treffpunkt: $place' : 'Treffpunkt: $place',
    (_, null) => moved ? '$by hat den Treffpunkt verlegt' : '$by hat einen Treffpunkt gesetzt',
    (_, _) => moved ? '$by: neuer Treffpunkt $place' : '$by: Treffpunkt $place',
  };
  String noticeMeetTime(String time) => 'Etwa $time für dich';
  String get noticeMeetTap => 'Tippe hier, um ihn auf der Karte zu sehen';
  String get noticeMeetChannel => 'Treffpunkt';
  String get noticeMeetCancelled => 'Treffpunkt aufgehoben';

  String noticeMessage(String by, MessageKind kind) => switch (kind) {
    MessageKind.waiting => '$by wartet auf dich',
    MessageKind.onBreak => '$by macht Pause',
    MessageKind.goingOn => '$by fährt weiter',
    MessageKind.comeToMe => '$by: Komm zu mir',
    MessageKind.onMyWay => '$by ist unterwegs',
  };
  String get noticeMessageChannel => 'Nachrichten aus der Gruppe';
  String noticeHelp(String by) => '$by braucht Hilfe';
  String get noticeHelpChannel => 'Hilferufe';
  String get noticeHelpNoPlace => 'Standort noch unbekannt. Tippe hier für mehr.';
  String noticeHelpOver(String by) => 'Der Hilferuf von $by ist vorbei';
  String get noticeHelpOverChannel => 'Hilferuf ist vorbei';
  String get noticeHelpLost => 'Niemand sieht mehr deinen Hilferuf';
  String get noticeHelpLostText => 'Ruf die 112 an, wenn du noch Hilfe brauchst.';
  // While nothing is recorded, the one notification of my own call for help.
  String get noticeMyHelpNotSent => 'Hilferuf noch nicht gesendet';
  String get noticeMyHelpNotSentText =>
      'Wenn es dringend ist, ruf die 112 an. Deine Freunde erfahren es, sobald du Empfang hast.';
  String noticeMyHelpSent(String time) => 'Hilferuf um $time gesendet';
  String get noticeMyHelpSentText => 'Tippe hier, wenn es dir wieder gut geht.';
  String get noticeMyHelpOver => 'Dein Hilferuf ist vorbei';
  String get noticeMyHelpOverText => 'Deine Freunde erfahren es, sobald du Empfang hast.';
  String get noticeMyHelpInterrupted => 'Dein Hilferuf wurde unterbrochen';
  String get noticeMyHelpInterruptedText =>
      'Dein Handy hat die App gestoppt. Tippe hier, damit dein Hilferuf weiterläuft.';
  String get noticeMemberTap => 'Tippe hier, um zu sehen, wo';

  String get noticeSkiTimeStarted => 'Aufzeichnung gestartet';
  String noticeSkiTimeStartedText(String from, String to) =>
      'Eingestellt von $from bis $to. Tippe hier, um deinen Tag zu sehen.';
  String get noticeSkiTimeStartedChannel => 'Aufzeichnung von selbst gestartet';
  String get noticeSkiTimeTap => 'Tippen, um aufzuzeichnen';
  String get noticeSkiTimeTapText => 'Dein Handy lässt die App nicht von selbst starten.';
  String get noticeSkiTimeTapChannel => 'Erinnerung an die Aufzeichnung';

  // recording by itself
  String get skiTimes => 'Von selbst aufzeichnen';
  String get skiTimesOff => 'Aus';
  String get everyDay => 'Täglich';
  String skiTimesFromTo(Set<int> days, String from, String to) =>
      '${skiDays(days)} von $from bis $to';
  String skiTimesText(Set<int> days, String from, String to) =>
      '${skiTimesFromTo(days, from, to)}, auch wenn die App geschlossen ist.';
  String get skiTimesDays => 'Tage';
  String get skiTimesFrom => 'Von';
  String get skiTimesTo => 'Bis';
  String get skiTimesLastDay => 'Letzter Tag';
  String get skiTimesMissing => 'Die App kann nicht von selbst starten';
  String skiTimesMissingText(String from) =>
      'Bis das erlaubt ist, bekommst du um $from eine Benachrichtigung zum Antippen.';
  String get skiTimesMissingNoNotice => 'Bis das erlaubt ist, drück selbst auf Start.';
  String get goodToKnow => 'Gut zu wissen';
  List<String> skiTimesNotes(String to) => [
    'Nach $to endet die Aufzeichnung, sobald du eine Stunde weder Ski noch Lift gefahren bist.',
    'Pause und Stopp gehen wie immer. Nach Stopp startet sie an diesem Tag nicht noch einmal.',
    'Tage ohne Lift oder Abfahrt werden nicht gespeichert.',
    'Während der Aufzeichnung sieht deine Gruppe, wo du bist.',
  ];
  String get skiTimesOffer => 'Morgen von selbst starten?';
  String get skiTimesChoose => 'Zeiten wählen';
  String skiTimesToday(String from) => 'Startet von selbst um $from';
  String get skiTimesTodayText => 'Drück auf Start, wenn du früher anfangen willst.';
  String get skipToday => 'Heute nicht';
  String get skiTimesSkipped => 'Startet heute nicht von selbst';
  String get skiTimesSkippedText => 'Du kannst trotzdem auf Start drücken.';
  String startAfterAll(String from) => 'Doch um $from starten';
  String skiTimesTomorrow(String from) => 'Startet morgen um $from von selbst';
  String skiTimesNext(int weekday, String from) =>
      'Startet am ${weekdayNames[weekday - 1]} um $from von selbst';

  // quick messages and help
  String get messageTitle => 'Freunden Bescheid geben';
  Map<MessageKind, String> get messages => const {
    MessageKind.waiting: 'Ich warte auf dich',
    MessageKind.onBreak: 'Ich mache Pause',
    MessageKind.goingOn: 'Ich fahre weiter',
    MessageKind.comeToMe: 'Komm zu mir',
    MessageKind.onMyWay: 'Ich bin unterwegs',
  };
  String get messageSent => 'An deine Freunde gesendet';
  String get helpTitle => 'Hilfe rufen';
  String call(String number) => '$number anrufen';
  String get helpPosition => 'Dein Standort zum Vorlesen';
  String get helpNoPosition => 'Standort wird gesucht …';
  String north(String degrees) => 'Nord $degrees°';
  String south(String degrees) => 'Süd $degrees°';
  String east(String degrees) => 'Ost $degrees°';
  String west(String degrees) => 'West $degrees°';
  String helpHeight(String height) => 'Höhe $height';
  String helpAccuracy(String metres) => 'Auf $metres genau';
  String helpPositionOld(String ago) => 'Hier warst du $ago';
  String get helpFriends => 'Deine Freunde';
  String get helpHold => 'Halten, um Hilfe zu rufen';
  String get helpFriendsText =>
      'Freunde, die gerade aufzeichnen oder die App offen haben, sehen, wo du bist, wenn ihr beide Empfang habt. Die Rettung wird damit nicht gerufen.';
  String get helpNotSent => 'Noch nicht gesendet';
  String get helpNotSentText =>
      'Deine Freunde wissen noch nichts. Dein Handy versucht es weiter, bis es Empfang hat. Wenn es dringend ist, ruf die 112 an.';
  String get helpNotSentKeepOpen =>
      'Deine Freunde wissen noch nichts. Lass die App offen und das Display an, bis dein Hilferuf gesendet ist. Wenn es dringend ist, ruf die 112 an.';
  String helpSent(String time) => 'Um $time gesendet';
  String get helpNoAnswer => 'Noch keine Antwort. Wenn es dringend ist, ruf die 112 an.';
  String get helpNoPlaceSent =>
      'Dein Handy weiß noch nicht, wo du bist. Lass diese Seite offen, bis es das weiß.';
  String get helpNoPlaceYet =>
      'Dein Handy weiß noch nicht, wo du bist. Sobald es das weiß, sehen es auch deine Freunde.';
  String get helpMoveKeepOpen =>
      'Wenn du dich wegbewegst, sehen deine Freunde das nur, solange diese Seite offen ist.';
  String get helpLost => 'Niemand sieht mehr deinen Hilferuf';
  String get helpLostText =>
      'Du bist nicht mehr in der Gruppe, oder sie ist zu Ende. Wenn du noch Hilfe brauchst, ruf die 112 an.';
  String get helpOver => 'Mir geht es wieder gut';
  String friendNeedsHelp(String ago) => 'Braucht Hilfe, $ago gerufen';
  String emergencyNumber(EmergencyNumber number) => switch (number) {
    EmergencyNumber.mountainRescue => 'Bergrettung in Österreich',
    EmergencyNumber.europe => 'Notruf in ganz Europa',
  };
  String callFailed(String number) => 'Die Telefon-App ging nicht auf. Wähle die $number selbst.';
  String skiPatrol(String area) => 'Pistenrettung $area';
  String skiPatrolOwn(String area) => 'Pistenrettung $area, deine Nummer';
  String get patrolHours =>
      'Die Pistenrettung ist da, solange die Lifte laufen. Sonst ruf die 112 an.';
  String patrolSource(String month) => 'Nummer von der Seite des Skigebiets, geprüft im $month.';
  String patrolOld(String ago) => 'Das ist die Pistenrettung dort, wo du $ago warst.';
  String get patrolAdd => 'Nummer der Pistenrettung eintragen';
  String get patrolOther => 'Steht auf dem Schild eine andere Nummer?';
  String get patrolChange => 'Deine Nummer ändern';
  String get patrolNumber => 'Nummer';
  String get patrolHint => 'Wie auf dem Schild';
  String get patrolNote =>
      'Mit Ländervorwahl, etwa +43, geht sie auch mit einer SIM-Karte aus einem anderen Land. Sie bleibt auf diesem Handy und ist auch ohne Empfang da.';
  String get youCalledForHelp => 'Du hast Hilfe gerufen';
  String get helpWhere => 'Standort';
  String get helpWhereUnknown => 'Das Handy kennt seinen Standort nicht. Versuch dort anzurufen.';
  String get youAreOnYourWay => 'Du hast gesagt, dass du unterwegs bist';
  String youSaid(String message) => 'Du: $message';
  String get takeBack => 'Zurücknehmen';
}

class RouteTextsDe extends RouteTexts {
  const RouteTextsDe();

  // planning
  String get plan => 'Route planen';
  String get tapGoal => 'Tippe an, wohin du willst';
  String get tapStart => 'Tippe an, wo es losgeht';
  String get tapNext => 'Tippe an, wohin es weitergeht';
  String get start => 'Start';
  String get savedRoutes => 'Gespeicherte Routen';
  String get nothingHere =>
      'Hier ist nichts. Tippe auf einen Lift, eine Piste oder eine Hütte, oder halte eine andere Stelle gedrückt.';
  String get full => 'Diese Route ist lang genug.';
  String down(String lift) => '$lift hinunter';
  String about(String duration, String until) => 'etwa $duration, bis\u00A0$until';
  String hard(String distance, Difficulty hardest, {required bool ungroomed}) =>
      '$distance auf ${S.pisteKind(hardest, ungroomed: ungroomed)}';

  // saving and sharing
  String get share => 'Mit der Gruppe teilen';
  String get shareTitle => 'Route teilen';
  String get save => 'Speichern';
  String get saveTitle => 'Route speichern';
  String get onlyMe => 'Nur für mich';
  String get name => 'Name';
  String get nameDefault => 'Unsere Route';
  String get setOff => 'Wann geht es los?';
  String get now => 'Jetzt';
  String get otherTime => 'Andere Zeit';
  String tomorrow(String time) => 'Morgen $time';
  String get groupEndsBefore => 'Die Gruppe endet vorher.';
  String get shared => 'Alle in der Gruppe sehen jetzt die Route.';
  String get everybody => 'Alle';
  String get onlyNear => 'Nur die in deiner Nähe';
  String who(List<String> names) =>
      names.length <= 3 ? S.listOf(names) : '${names.length} Personen';
  String shareWith(String who) => 'Mit $who teilen';
  String sharedWith(String who) => 'Geteilt mit $who.';
  String get saved => 'Route gespeichert.';
  String get deleteTitle => 'Diese Route löschen?';
  String get deleteKeep => 'Behalten';

  // on the way
  String next(String name) => 'Als Nächstes: $name';
  String last(String name) => 'Zuletzt: $name';
  String first(String name) => 'Start: $name';
  String until(String name, String time) => '$name, bis\u00A0$time';
  String get done => 'Route geschafft';
  String get theEnd => 'Ende';
  String get loading => 'Suche den Weg';
  String get unknown => 'Noch nicht auf deiner Skikarte';
  String get remove => 'Route entfernen';
  String get removed => 'Route entfernt.';
  String get removeMine => 'Von meiner Karte entfernen';
  String get removedMine => 'Nur von deiner Karte entfernt.';
  String get removeForAll => 'Für alle entfernen';
  String get everybodyHasIt => 'Alle in der Gruppe haben sie.';
  String get showGroups => 'Route der Gruppe zeigen';
  String get passed => 'Erledigt';

  // the way to a hut, lift or piste
  String get here => 'Route hierher';
  String get addStop => 'Ziel hinzufügen';
  String get addHere => 'Zur Route';
  String get changeStart => 'Start ändern';
  String get replaced => 'Route ersetzt.';
  String get added => 'Zur Route hinzugefügt.';
  String get changedMine => 'Nur auf deiner Karte geändert.';
  String get shareChanged => 'Teilen';
  String get endsThere => 'Die Route endet schon dort.';
  String get savePlace => 'Diesen Ort speichern';
  String get savePlaceTitle => 'Ort speichern';
  String get deletePlace => 'Diesen Ort löschen';
  String get placeDeleted => 'Ort gelöscht.';

  // back to the others
  String get backToGroup => 'Zurück zur Gruppe';
  String get backToRoute => 'Zurück zur Route';
  String get catchThem => 'Hier holst du sie ein';
  String get goOnFrom => 'Hier geht es weiter';
  String get theGroup => 'Die Gruppe';
  String get noWayBack => 'Kein Weg zurück gefunden. Stimmt dein Standort?';
  String onPiste(String piste) => 'Auf $piste';
  String pisteStart(String piste) => 'Anfang von $piste';
  String pisteEnd(String piste) => 'Ende von $piste';
  String get walk => 'Zu Fuß';
  String onFoot(String distance) => '$distance zu Fuß';
}
