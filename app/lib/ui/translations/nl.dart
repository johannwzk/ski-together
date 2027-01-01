// ignore_for_file: annotate_overrides
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../route/route_strings.dart';
import '../strings.dart';

/// Dutch. Short and informal ("je").
class TextsNl extends Texts {
  const TextsNl();

  // changing a day
  String get notesTitle => 'Notitie en foto’s';
  String get noteTitle => 'Je notitie';
  String get noteAdd => 'Notitie schrijven';
  String get noteEdit => 'Notitie wijzigen';
  String get noteHint => 'Wat was er die dag bijzonder?';
  String get photosAdd => 'Foto’s toevoegen';
  String get photosFailed => 'De foto’s konden niet worden toegevoegd. Probeer het opnieuw.';
  String photo(int n, int all) => 'Foto $n van $all';
  String get photoDelete => 'Foto verwijderen';
  String get photoDeleted => 'Foto verwijderd';
  String get shareDay => 'Deze dag delen';
  String get sharePicture => 'Afbeelding delen';
  String get edit => 'Bewerken';
  String get cutTitle => 'Inkorten';
  String get cutText =>
      'Wat je afknipt, blijft op deze telefoon. Je kunt het hier altijd terughalen.';
  String get cutStart => 'Begin';
  String get cutEnd => 'Einde';
  String get cutWhole => 'Hele opname';
  String get minuteEarlier => 'een minuut eerder';
  String get minuteLater => 'een minuut later';
  String get splitTitle => 'In tweeën delen';
  String get splitText => 'Zo krijg je twee dagen met elk hun eigen cijfers.';
  String get splitAt => 'Tweede deel begint om';
  String get splitSave => 'Hier delen';
  String get joinTitle => 'Samenvoegen';
  String get joinText => 'Welke opname van deze dag hoort erbij?';
  String get undo => 'Ongedaan maken';
  String get dayCut => 'Opgeslagen';
  String get daySplit => 'Dit zijn nu twee dagen';
  String get dayJoined => 'Dit is nu één dag';
  String get dayDeleted => 'Dag verwijderd';
  String get binTitle => 'Onlangs verwijderd';
  String binText(int days) =>
      'Verwijderde dagen blijven hier $days dagen staan. Daarna zijn ze voorgoed weg.';
  String keptUntil(String date) => 'Blijft tot $date';
  String get bringBack => 'Terugzetten';
  String get dayBack => 'De dag is terug';
  String get deleteForGood => 'Voorgoed verwijderen';
  String get deleteForGoodTitle => 'Deze dag voorgoed verwijderen?';
  String get editFailed => 'Dat lukte niet. Er is niets veranderd.';

  // backup
  String get backupTitle => 'Back-up';
  String get backupNever => 'Nog geen back-up';
  String backupSaved(String date) => 'Laatste back-up: $date';
  String get backupText =>
      'Al je dagen met foto’s, instellingen en routes in één bestand. Bewaar het waar je wilt. Bij het terugzetten gaat nooit een dag verloren.';
  String get backupSave => 'Back-up opslaan';
  String get backupRestore => 'Back-up terugzetten';
  String get gpxSaveAll => 'Alle dagen opslaan als GPX';
  String get backupDone => 'Back-up opgeslagen.';
  String get gpxSaved => 'Dagen opgeslagen als GPX.';
  String get backupFailed => 'Dat is niet gelukt. Is er genoeg ruimte vrij?';
  String get backupTooNew => 'Deze back-up komt van een nieuwere versie. Werk eerst de app bij.';

  // tabs
  String get tabTogether => 'Samen';
  String get tabDay => 'Mijn dag';
  String get tabHistory => 'Geschiedenis';

  // common
  String get cancel => 'Annuleren';
  String get notNow => 'Niet nu';
  String get continueOn => 'Verder';
  String get save => 'Opslaan';
  String get close => 'Sluiten';
  String get done => 'Klaar';
  String get next => 'Volgende';
  String get back => 'Terug';
  String get you => 'Jij';
  String get youObject => 'jou';
  String get tryAgain => 'Opnieuw proberen';
  String get settings => 'Instellingen';
  String get lessThanAMinute => 'minder dan 1 min';
  String get justNow => 'zojuist';
  String ago(String span) => '$span geleden';
  List<String> get months => const [
    'januari',
    'februari',
    'maart',
    'april',
    'mei',
    'juni',
    'juli',
    'augustus',
    'september',
    'oktober',
    'november',
    'december',
  ];
  String monthTitle(int month) => const [
    'Januari',
    'Februari',
    'Maart',
    'April',
    'Mei',
    'Juni',
    'Juli',
    'Augustus',
    'September',
    'Oktober',
    'November',
    'December',
  ][month - 1];
  String date(DateTime day, {required bool withYear}) =>
      '${weekdays[day.weekday - 1]} ${day.day} ${months[day.month - 1]}${withYear ? ' ${day.year}' : ''}';
  String get decimalPoint => ',';
  String daysAgo(int n) => ago(dayCount(n));
  String listOf(List<String> names) => names.length < 2
      ? names.join()
      : '${names.sublist(0, names.length - 1).join(', ')} en ${names.last}';
  String get tonight => 'vannacht';
  String get tomorrowNight => 'morgennacht';
  String weekdayNight(int weekday) => '${weekdayNames[weekday - 1]}nacht';
  List<String> get weekdayNames => const [
    'maandag',
    'dinsdag',
    'woensdag',
    'donderdag',
    'vrijdag',
    'zaterdag',
    'zondag',
  ];
  List<String> get weekdays => const ['ma', 'di', 'wo', 'do', 'vr', 'za', 'zo'];

  // recording
  String get start => 'Start';
  String get resume => 'Verder';
  String get pause => 'Pauze';
  String get stop => 'Stop';
  String get stopTitle => 'Deze dag beëindigen?';
  String get stopText => 'Hij wordt opgeslagen in Geschiedenis. Je kunt altijd opnieuw starten.';
  String get stopConfirm => 'Beëindigen en opslaan';
  String get stopKeep => 'Doorgaan met opnemen';
  String get recording => 'Opname loopt';
  String get paused => 'Gepauzeerd';
  String pausedSince(String time) => 'Gepauzeerd sinds $time';
  String get pausedText => 'Er wordt niets opgenomen.';
  String get saveFailed => 'Je dag kan niet worden opgeslagen';
  String get saveFailedText =>
      'De opslag van je telefoon is waarschijnlijk vol. Verwijder iets, de app blijft het proberen.';
  String get noGps => 'Wachten op gps';
  String recordingSince(String time) => 'Opname sinds $time';

  // problems with recording
  String get fix => 'Oplossen';
  String get later => 'Later';
  Map<RecordingIssue, String> get issueTitles => const {
    RecordingIssue.locationPermission: 'Locatie is niet toegestaan',
    RecordingIssue.preciseLocation: 'Alleen globale locatie is toegestaan',
    RecordingIssue.locationServiceOff: 'Locatie staat uit',
    RecordingIssue.notificationPermission: 'Meldingen staan uit',
    RecordingIssue.batteryOptimization: 'Batterijbesparing kan de opname stoppen',
    RecordingIssue.backgroundLocation: 'Locatie is niet altijd toegestaan',
    RecordingIssue.batterySaver: 'Energiebesparing staat aan',
  };
  String get notAllAllowed => 'Nog niet alles is toegestaan';
  Map<RecordingIssue, String> get issueTexts => const {
    RecordingIssue.locationPermission: 'Zonder je locatie kan er niets worden opgenomen.',
    RecordingIssue.preciseLocation:
        'Zo kan je dag niet worden opgenomen. De locatie zit er een kilometer of meer naast.',
    RecordingIssue.locationServiceOff: 'Zolang locatie uit staat, wordt er niets opgenomen.',
    RecordingIssue.notificationPermission:
        'Je ziet niet of de opname loopt en ook geen nieuw afspreekpunt.',
    RecordingIssue.batteryOptimization: 'Met het scherm uit kan een deel van je dag ontbreken.',
    RecordingIssue.backgroundLocation:
        'Als je telefoon de app sluit, gaat de opname niet vanzelf verder.',
    RecordingIssue.batterySaver: 'Met energiebesparing aan en het scherm uit wordt er niets opgenomen en zien je vrienden je niet.',
  };

  // live numbers
  String get speed => 'Snelheid';
  String get maxSpeed => 'Topsnelheid';
  String get avgSpeed => 'Gemiddeld';
  String get now => 'Nu';
  String get steepness => 'Helling';
  String get steepest => 'Steilst';
  String get average => 'Gemiddeld';
  String get altitude => 'Hoogte';
  String get highest => 'Hoogst';
  String get lowest => 'Laagst';
  String get skiDistance => 'Geskied';
  String get liftDistance => 'In liften';
  String get totalDistance => 'Totaal';
  String get descentLabel => 'Hoogtemeters';
  String downBy(String height) => '$height omlaag';
  String upBy(String height) => '$height omhoog';
  String get ascent => 'Omhoog';
  String get vertical => 'Hoogteverschil';
  String get length => 'Lengte';
  String get time => 'Tijd';
  String get skiing => 'Skiën';
  String get lifts => 'Liften';
  String get rest => 'Pauze';
  String get skiDay => 'Skidag';
  String get runs => 'Afdalingen';
  String get topIn => 'Boven over';

  // my day
  String get dayIdleTitle => 'Klaar als jij het bent';
  String get dayIdleText =>
      'Druk bij de eerste lift op Start. Afdalingen, liften en pauzes worden vanzelf herkend, ook buiten de piste.';
  String get dayTimeline => 'Je dag';
  String get dayEmpty => 'Hier verschijnt je eerste lift of afdaling.';
  String get showDay => 'Deze dag tonen';
  String get breaks => 'Pauzes';
  String get earlier => 'Eerder';
  String get laterOn => 'Later';
  String get segmentRun => 'Afdaling';
  String get segmentLift => 'Lift';
  String get segmentRest => 'Pauze';
  String get segmentWait => 'Pauze / wachten';
  String get offPiste => 'Buiten de piste';

  // history
  String get historyEmptyTitle => 'Nog geen skidagen';
  String get historyEmptyText =>
      'Dagen die je opneemt blijven hier, op deze telefoon. Kom je van een andere app of telefoon? Sla je dagen daar op als GPX of als back-up en neem ze mee.';
  String get importDays => 'Dagen importeren';
  String season(int startYear) => 'Seizoen $startYear/${(startYear + 1) % 100}';
  String get allSeasons => 'Alle';
  String get bests => 'Records';
  String get bestDay => 'Meeste hoogtemeters';
  String get fastestRun => 'Snelste afdaling';
  String get longestRun => 'Langste afdaling';
  String get steepestRun => 'Steilste afdaling';
  String get days => 'Dagen';
  String dayCount(int n) => n == 1 ? '1 dag' : '$n dagen';
  String runCount(int n) => n == 1 ? '1 afdaling' : '$n afdalingen';
  String liftCount(int n) => n == 1 ? '1 lift' : '$n liften';
  String get imported => 'Geïmporteerd';
  String get undoImport => 'Ongedaan maken';
  String get importReading => 'Je dagen worden gelezen';
  String importProgress(int done, int total) => '$done van $total bestanden';
  String importDone(ImportResult r) {
    final fresh = r.imported + r.extended > 0;
    final known = r.duplicates;
    if (!fresh && known == 0) return 'Geen skidagen gevonden in deze bestanden.';
    if (!fresh) return known == 1 ? 'Deze dag was er al.' : 'Alle $known waren er al.';
    return '${[if (r.imported > 0) '${dayCount(r.imported)} toegevoegd', if (r.extended > 0) '${dayCount(r.extended)} langer gemaakt', if (known > 0) known == 1 ? '1 was er al' : '$known waren er al'].join(', ')}.';
  }

  String importUnreadable(List<String> files) {
    final more = files.length - 3;
    return 'Niet leesbaar: ${files.take(3).join(', ')}${more > 0 ? ' en nog $more' : ''}';
  }

  String get importFailed =>
      'De bestanden konden niet worden gelezen. Kies GPX-bestanden of een zip daarvan.';
  String get avgSkiSpeed => 'Gemiddeld tijdens het skiën';
  String get liftDistanceLong => 'Afstand in liften';
  String get totalDistanceLong => 'Totale afstand';
  String get highestPoint => 'Hoogste punt';
  String get lowestPoint => 'Laagste punt';
  String get steepestPart => 'Steilste stuk';
  String get avgSlope => 'Helling gemiddeld';
  String over(String length) => 'Over $length';
  String get rename => 'Naam wijzigen';
  String get renameTitle => 'Naam van deze dag';
  String get share => 'Delen als GPX';
  String get shareFailed => 'Delen is niet gelukt. Probeer het opnieuw.';
  String get delete => 'Verwijderen';
  String get sessionMissing => 'Deze dag kon niet worden geopend.';
  String get more => 'Meer';
  String get colorBySpeed => 'Snelheid';
  String get colorBySteepness => 'Helling';
  String get chartTitle => 'Verloop van de dag';
  String get chartAltitude => 'Hoogte';
  String get chartSpeed => 'Snelheid';
  String get chartByDistance => 'Afstand';
  String get chartByTime => 'Tijd';
  String get fastRide => 'Snelste stuk';
  String get fastRideText =>
      'Vanaf 100 m is het de gemiddelde snelheid. Tik op een regel om die op de kaart te zien.';
  String get wholeDay => 'Hele dag';
  String get numbers => 'Cijfers';
  String get recordTime => 'Totale tijd';
  String get showOnMap => 'Op de kaart tonen';

  // a day in detail
  String get runsAndLifts => 'Afdalingen en liften';
  String get momentSlider => 'Moment op de kaart';
  String get largerMap => 'Grotere kaart';
  String get smallerMap => 'Kleinere kaart';
  String get replayStart => 'Afspelen';
  String get replayPause => 'Pauze';
  String get replaySpeed => 'Afspeelsnelheid';
  String get runParts => 'Pistes van deze afdaling';
  String partSteepness(String average, String steepest) => 'Helling $average, max $steepest';
  String upTo(String speed) => 'max $speed';
  String onAverage(String speed) => 'gemiddeld $speed';

  // map
  String get locateMe => 'Naar mijn locatie';
  String get search => 'Zoeken op de kaart';
  String get searchHint => 'Lift, piste, hut';
  String get searchClear => 'Wissen';
  String get searchNothing => 'Op je skikaart staat niets met die naam.';
  Map<FindKind, String> get findKinds => const {
    FindKind.hut: 'Hutten',
    FindKind.toilets: 'Toiletten',
    FindKind.lift: 'Liften',
    FindKind.piste: 'Pistes',
    FindKind.own: 'Mijn plek',
  };
  String get fitAll => 'Iedereen tonen';
  String get layers => 'Kaartweergave';
  String get colorPistes => 'Pistes kleuren op';
  String get byDifficulty => 'Moeilijkheid';
  String get bySteepness => 'Helling';
  String get fadeHarder => 'Pistes vervagen die te moeilijk voor me zijn';
  String get showSkiRoutes => 'Skiroutes';
  String get steepnessNote => 'Helling van de piste, niet het lawinegevaar.';
  String get steepnessColorsTitle => 'Kleuren voor de helling';
  Map<SteepnessColors, String> get steepnessColors => const {
    SteepnessColors.greenToRed: 'Groen tot rood',
    SteepnessColors.blueToRed: 'Blauw tot rood, ook voor kleurenblinden',
    SteepnessColors.yellowToViolet: 'Geel tot violet',
    SteepnessColors.blues: 'Blauwtinten',
    SteepnessColors.grayToRed: 'Alleen steile stukken in rood',
  };
  String get noPosition => 'Je locatie is nog niet bekend. Ga naar buiten of wacht even.';
  String get mapOffline => 'Geen verbinding. Liften en pistes zijn van de vorige keer.';
  String get mapMissing => 'Geen verbinding. Liften en pistes ontbreken nog.';
  String get mapLoading => 'Liften en pistes laden';

  // friends
  String get pausedSharing => 'Locatie verborgen';
  String sittingOut(String since) => 'Skiet niet mee sinds $since';
  String get noPositionYet => 'Nog geen locatie';
  // A lift without a name is called by its type: "Stoeltjeslift".
  String onLift(String name) => liftTypes.containsValue(name) ? onALift : 'In lift $name';
  String get onALift => 'In een lift';
  String skiingOn(String name) => 'Skiet op ${_piste(name)}';

  /// "piste 11" in the middle of a sentence.
  static String _piste(String name) => name.startsWith('Piste') ? 'p${name.substring(1)}' : name;
  String get skiingOff => 'Skiet buiten de piste';
  String get takingBreak => 'Houdt pauze';
  String takingBreakSince(String min) => 'Al $min pauze';
  String seen(String ago) => 'Laatst gezien $ago';
  String at(String name, String time) => '$name om $time';
  String since(String name, String time) => '$name sinds $time';
  String get distance => 'Afstand';
  String get lastPlace => 'Laatst bekende plek';
  String ifTheyStayOn(String piste) => 'Bij verder skiën op ${_piste(piste)}';
  String get ifTheyGoOn => 'Als het snel verdergaat';
  String get ifTheyTurnOff => 'Bij eerder afslaan';
  String get meetThere => 'Daar afspreken';
  String get toTheTop => 'tot boven';
  String get toTheBottom => 'tot beneden';
  String probablyAt(String place) => 'Waarschijnlijk hier: $place';
  String standingOnLift(String name) => '${onLift(name)}, staat stil';
  String stoppedOn(String piste) => 'Staat stil op ${_piste(piste)}';
  String estimatedSince(String ago) => 'Laatst gezien $ago, geschat';
  String lastSeen(String ago) => 'Laatst gezien $ago';
  String lastSeenOn(String ago, String on) => 'Laatst gezien $ago: ${_piste(on)}';
  String lastSeenBattery(String ago, int percent) =>
      'Laatst gezien $ago, batterij was $percent\u00A0%';
  @override
  String lastSeenBatterySaver(String ago) => 'Laatst gezien $ago, energiebesparing staat aan';
  @override
  String get silentGuess => 'Misschien geen bereik, of energiebesparing staat aan.';
  String get possibleAccident => 'Mogelijk ongeluk';
  String get possibleAccidentText =>
      'De telefoon voelde tijdens het skiën een harde klap en is sindsdien niet bewogen. Bel misschien even.';
  String away(String distance) => '$distance ver';
  String lowBattery(int percent) => 'Batterij $percent\u00A0%';
  String get youNotSharing => 'Druk op Start zodat je vrienden je zien';
  String get youNotSharingPaused => 'Gepauzeerd. Je vrienden zien waar je bent gestopt.';
  String get showMe => 'Mij tonen';
  String headCount(int n) => n == 1 ? 'Alleen jij' : '$n mensen';
  String get youPaused => 'Niemand ziet waar je bent.';
  String get youSitOut => 'Je skiet even niet mee. De anderen plannen zonder jou.';
  String get joinInAgain => 'Weer mee';
  String get alone => 'Er is nog niemand anders. Nodig je vrienden uit.';
  String offline(String ago) => 'Geen verbinding. Laatste update $ago.';
  String get connecting => 'Verbinden';

  // meeting
  String get whereToMeet => 'Waar spreken we af?';
  String get meetHere => 'Hier afspreken';
  @override
  String get whoIsHere => 'Op deze plek';
  String get meetTitle => 'Goede afspreekpunten';
  String get meetNote => 'De tijden zijn schattingen voor de pistes die iedereen skiet.';
  String meetShortWay(int people) => 'Dichtbij voor $people van jullie';
  String get meetSearching => 'Plekken zoeken waar iedereen kan komen';
  String liftTop(String lift) => 'Bergstation $lift';
  String liftBottom(String lift) => 'Dalstation $lift';
  String pisteBottom(String piste) => 'Onderaan ${_piste(piste)}';
  String pistesMeet(String one, String other) =>
      'Waar ${_piste(one)} en ${_piste(other)} samenkomen';
  String get meetHereTitle => 'Hier afspreken?';
  String meetWithout(List<String> names) => 'Zonder ${listOf(names)}: geen actuele locatie.';
  @override
  String myPlaceOld(String ago) => 'Je locatie is van $ago.';
  String get meetWho => 'Wie komt er?';
  String get meetTooFew => 'Kies minstens twee mensen.';
  String meetHardPiste(
    String name,
    String distance,
    Difficulty hardest, {
    required bool ungroomed,
  }) => '$name moet $distance ${pisteKind(hardest, ungroomed: ungroomed)} skiën.';
  String meetHardPisteYou(String distance, Difficulty hardest, {required bool ungroomed}) =>
      'Je moet $distance ${pisteKind(hardest, ungroomed: ungroomed)} skiën.';
  String meetNeedsLift(String name) => '$name heeft een lift nodig die misschien al dicht is.';
  String get meetNeedsLiftYou => 'Je hebt een lift nodig die misschien al dicht is.';
  String get meetNeedLift => 'Sommigen hebben een lift nodig die misschien al dicht is.';
  String get meetTimes => 'Hoe lang het duurt';
  String get meetMoved => 'Afspreekpunt gekozen.';
  String meetReplaceTitle(String old) => '‘$old’ vervangen?';
  String meetReplaceText(String place) => 'Het afspreekpunt wordt dan ‘$place’.';
  String get meetReplace => 'Vervangen';
  String get meetKeep => 'Behouden';
  String youSki(Difficulty hardest) => 'Je skiet hoogstens ${_color(hardest)} pistes';
  String get change => 'Wijzigen';
  String get meetNone =>
      'Geen plek gevonden waar iedereen kan komen. Houd de kaart ingedrukt om er zelf een te kiezen.';
  String get meetAnywhere => 'Overal';
  String get meetRestaurants => 'Restaurants';
  String get meetNoRestaurant => 'Geen restaurant op de kaart dat jullie kunnen bereiken.';
  String get meetPoint => 'Afspreekpunt';
  String meetBy(String name) => 'Gekozen door $name';
  String get meetByYou => 'Gekozen door jou';
  String get meetClear => 'Weghalen';
  String get meetOwnName => 'Naam van de plek';
  String meetWait(String time) => 'Langste wachttijd $time';
  Map<PlaceKind, String> get placeKinds => const {
    PlaceKind.hut: 'Hut',
    PlaceKind.restaurant: 'Restaurant',
    PlaceKind.cafe: 'Café',
    PlaceKind.bar: 'Bar',
    PlaceKind.toilets: 'Toiletten',
  };
  String placeAway(String time) => '$time hiervandaan';
  String get placeHere => 'Je bent hier';
  String noWay(OutOfReach why) => switch (why) {
    OutOfReach.startOffMap => 'Je bent te ver van de liften en pistes op je kaart',
    OutOfReach.goalOffMap => 'Die plek is te ver van de liften en pistes op je kaart',
    OutOfReach.notConnected => 'Vanaf hier gaat er geen lift of piste naartoe',
  };
  String get alreadyThere => 'Er al';
  String get noRoute => 'Geen weg gevonden';

  // groups
  String get noGroupTitle => 'Skiën met vrienden';
  String get noGroupText => 'Zie elkaar op de kaart.';
  String lostGroupTitle(String name) => 'Je zit niet meer in ‘$name’';
  String groupOverTitle(String name) => '‘$name’ is afgelopen';
  String get groupOverText => 'Niemand ziet je meer.';
  String get lostGroupText =>
      'De groep is afgelopen of een beheerder heeft je verwijderd. Niemand ziet je daar nog.';
  String get createGroup => 'Groep maken';
  String get joinGroup => 'Meedoen met een groep';
  String get invite => 'Uitnodigen';
  String get inviteTitle => 'Vrienden uitnodigen';
  String get inviteText => 'Stuur de link of laat de code scannen.';
  String get inviteShare => 'Uitnodiging sturen';
  String inviteMessage(String link) => 'Ski vandaag met me mee: $link';
  String get inviteCopy => 'Link kopiëren';
  String get copied => 'Link gekopieerd.';
  String get groupName => 'Naam van de groep';
  String groupOf(String name) => 'Groep van $name';
  String get otherServer => 'Andere server gebruiken';
  String get server => 'Server';
  String get serverHelp => 'Je eigen server, of die van een vriend.';
  String get serverInvalid => 'Typ een adres zoals ski.example.org.';
  String serverFound(String name) => 'Verbonden met $name';
  String get createCode => 'Code voor nieuwe groepen';
  String get createCodeHelp =>
      'Deze server vraagt om een code. Die krijg je van wie de server beheert.';
  String get duration => 'Hoe lang';
  String get durationToday => 'Vandaag';
  String get durationTomorrow => 'Morgen';
  String durationDays(int n) => dayCount(n);
  String groupLasts(String night) => 'Tot $night. Daarna stopt de groep vanzelf.';
  String get joinScan => 'QR-code scannen';
  String get joinOr => 'of';
  String get joinPaste => 'Uitnodigingslink plakken';
  String get joinInvalid => 'Dit is geen uitnodigingslink. Vraag opnieuw om de link of de QR-code.';
  String get scanText => 'Richt de camera op de QR-code op de andere telefoon.';
  String get scanDenied =>
      'De camera is niet toegestaan. Sta hem toe in de instellingen van je telefoon, of plak de link.';
  String joinNamed(String group) => 'Meedoen met ‘$group’?';
  String get joinConfirmTitle => 'Meedoen met deze groep?';
  String get inviteOver => 'Deze uitnodiging is niet meer geldig';
  String get inviteOverText => 'Vraag je vrienden om een nieuwe.';
  String joinConfirmText(int members, String night) =>
      '${members == 1 ? '1 persoon' : '$members mensen'}, tot $night';
  String get joinConfirmNote => 'De groep ziet waar je bent terwijl je opneemt.';
  String joinLeavesOld(String name) => 'Je verlaat ‘$name’.';
  String get join => 'Meedoen';
  String get leaveGroup => 'Groep verlaten';
  String get leaveTitle => 'Deze groep verlaten?';
  String get leaveText => 'Je locatie wordt van de server verwijderd. Je opname loopt door.';
  String get leave => 'Verlaten';
  String get sitOut => 'Even niet meeskiën';
  String get sitOutText => 'Afspreekpunten worden zonder jou gepland. Je blijft op de kaart.';
  String get hideMe => 'Mijn locatie verbergen';
  String get hideMeText => 'Niemand ziet waar je bent. De opname loopt door.';
  String get admin => 'Beheerder';
  String get follower => 'Kijkt mee in de browser';
  String get leaveOut => 'Voorlopig niet meetellen';
  String get leaveOutText =>
      'Afspreekpunten worden zonder deze persoon gepland, die wel op de kaart blijft.';
  String get countIn => 'Weer meetellen';
  String get countInText => 'Afspreekpunten worden weer met deze persoon gepland.';
  String get makeAdmin => 'Beheerder maken';
  String get dropAdmin => 'Geen beheerder meer';
  String get removeMember => 'Uit de groep verwijderen';
  String removeTitle(String name) => '$name uit de groep verwijderen?';
  String get removeText =>
      'Deze persoon ziet hier dan niemand meer. De uitnodigingslink verandert, de oude werkt niet meer.';
  String get remove => 'Verwijderen';
  String get memberGone => 'Niet meer in de groep';
  String get editGroup => 'Groep wijzigen';
  String get lastsUntil => 'Hoe lang hij duurt';
  String get dayEarlier => 'Een dag minder';
  String get dayLater => 'Een dag meer';
  String get endGroup => 'Groep voor iedereen stoppen';
  String endTitle(String name) => '‘$name’ voor iedereen stoppen?';
  String get endText => 'Niemand ziet elkaar dan nog. Iedereen houdt de eigen opnames.';
  String groupEnds(String night) => 'Tot $night';
  String groupError(String code) => switch (code) {
    'offline' => 'Geen verbinding. Controleer je bereik en probeer het opnieuw.',
    'not_a_server' => 'Op dit adres staat geen groepsserver. Controleer de spelling.',
    'incompatible' => 'Deze server heeft een andere versie. Werk de app of de server bij.',
    'wrong_create_code' => 'De code klopt niet. Vraag het aan wie de server beheert.',
    'not_found' => 'Deze groep bestaat niet meer. Vraag om een nieuwe uitnodiging.',
    'group_full' => 'Deze groep is vol.',
    'too_many_requests' => 'Te veel pogingen. Wacht een minuut en probeer het opnieuw.',
    'member_gone' => 'Deze persoon heeft de groep al verlaten.',
    'not_admin' => 'Dat kan alleen een beheerder van de groep.',
    'unauthorized' => 'Je zit niet meer in deze groep. Doe opnieuw mee met een uitnodiging.',
    'bad_request' => 'De server heeft dit niet geaccepteerd. Controleer wat je hebt getypt.',
    _ => 'De server heeft een probleem. Probeer het zo opnieuw.',
  };

  // lifts and pistes
  Map<LiftType, String> get liftTypes => const {
    LiftType.chairLift: 'Stoeltjeslift',
    LiftType.gondola: 'Gondellift',
    LiftType.cableCar: 'Kabelbaan',
    LiftType.mixedLift: 'Stoeltjes- en gondellift',
    LiftType.funicular: 'Kabelspoorweg',
    LiftType.railway: 'Trein',
    LiftType.dragLift: 'Sleeplift',
    LiftType.tBar: 'Ankerlift',
    LiftType.jBar: 'Ankerlift',
    LiftType.platter: 'Pannenkoeklift',
    LiftType.ropeTow: 'Touwlift',
    LiftType.magicCarpet: 'Lopende band',
    LiftType.other: 'Lift',
  };
  String get rideTime => 'Reistijd';
  String estimateSource(LiftEstimate e) => switch (e.source) {
    LiftEstimateSource.mine => e.samples == 1 ? 'uit jouw rit' : 'uit jouw ${e.samples} ritten',
    LiftEstimateSource.group => 'uit ${e.samples} ritten van groepen',
    LiftEstimateSource.mapData => 'uit kaartgegevens',
    LiftEstimateSource.guess => 'geschat naar het soort lift',
  };
  String rideTimeSource(LiftEstimate e) => 'Reistijd ${estimateSource(e)}';
  String get heightProfile => 'Hoogteprofiel';
  String seats(int n) => '$n zitplaatsen';
  String persons(int n) => '$n personen';
  Map<Difficulty, String> get difficulties => const {
    Difficulty.novice: 'Beginners',
    Difficulty.easy: 'Makkelijk',
    Difficulty.intermediate: 'Gemiddeld',
    Difficulty.advanced: 'Moeilijk',
    Difficulty.expert: 'Heel moeilijk',
    Difficulty.extreme: 'Extreem',
    Difficulty.freeride: 'Skiroute',
    Difficulty.unknown: 'Niet ingedeeld',
  };
  Map<Difficulty, String> get difficultyColors => const {
    Difficulty.novice: 'Groen',
    Difficulty.easy: 'Blauw',
    Difficulty.intermediate: 'Rood',
    Difficulty.advanced: 'Zwart',
  };

  /// Follows "1,3 km".
  @override
  String get simpleMode => 'Eenvoudige modus';
  @override
  String get simpleModeText => 'De eenvoudige modus toont alleen je topsnelheid en afstand.';
  @override
  String get showEverything => 'Alles';
  @override
  String get whatIsShown => 'Wat je ziet';
  @override
  String get chooseShown => 'Kies wat je ziet';
  @override
  String get shownOffer => 'Te veel getallen? Kies wat je ziet';
  @override
  String get shownHint => 'Houd je vinger op iets om het te verbergen';
  @override
  String get shownKept => 'Of kies hier. Alles wordt nog steeds opgenomen.';
  @override
  String hidePart(String part) => '‘$part’ verbergen';
  @override
  String partHidden(String part) => '‘$part’ is verborgen. Je zet het terug in de instellingen.';
  @override
  String get shownDescent => 'Hoogtemeters, afdalingen en liften';
  @override
  String get shownOnMap => 'Getallen boven de kaart';
  @override
  String get slopeInPercent => 'Helling in procent';
  @override
  String get slopeInPercentText => '45° is 100%';
  @override
  String pisteKind(Difficulty d, {required bool ungroomed}) => switch (d) {
    Difficulty.novice => 'groene piste',
    Difficulty.easy => 'blauwe piste',
    Difficulty.intermediate => 'rode piste',
    Difficulty.advanced => 'zwarte piste',
    Difficulty.expert => 'heel moeilijke piste',
    Difficulty.extreme => 'extreem moeilijke piste',
    Difficulty.freeride when ungroomed => 'ongeprepareerde skiroute',
    Difficulty.freeride => 'mogelijk ongeprepareerde skiroute',
    Difficulty.unknown => 'niet-ingedeelde piste',
  };

  /// "rode", as in "rode piste".
  static String _color(Difficulty d) => switch (d) {
    Difficulty.novice => 'groene',
    Difficulty.easy => 'blauwe',
    Difficulty.intermediate => 'rode',
    _ => 'zwarte',
  };
  String pisteNumbers(List<String> refs) => 'Pistes ${refs.join(', ')}';
  String pisteNumber(String ref) => 'Piste $ref';
  String get unnamedPiste => 'Piste zonder naam';
  String junction(String pistes) => pistes.isEmpty ? 'Kruising' : 'Kruising $pistes';
  String get spot => 'Plek op de kaart';
  String get steepnessAlong => 'Helling van boven naar beneden';
  String get noProfile => 'Hiervoor zijn geen hoogtegegevens.';

  // settings
  String get yourName => 'Je naam';
  String get nameMissing => 'Typ je naam, zodat je vrienden je herkennen.';
  String get yourColor => 'Je kleur';
  String colorNumber(int n) => 'Kleur $n';
  String get hardestPiste => 'Moeilijkste piste die je skiet';
  String get hardestPisteText =>
      'Routes en afspreekpunten gaan alleen over moeilijkere pistes als er geen andere weg is.';
  String get askHardest => 'Welke pistes ski je graag?';
  String get askHardestText => 'Voor routes en afspreekpunten. Je kunt het later wijzigen.';
  String upToPiste(Difficulty hardest) => 'Tot en met ${difficultyColors[hardest]!.toLowerCase()}';
  String get appearance => 'Weergave';
  Map<ThemeChoice, String> get themes => const {
    ThemeChoice.system: 'Telefoon',
    ThemeChoice.light: 'Licht',
    ThemeChoice.dark: 'Donker',
  };
  String get language => 'Taal';
  String get languageOfPhone => 'Zoals op de telefoon';
  String get units => 'Eenheden';
  String get shareLiftTimes => 'Lifttijden delen';
  String get shareLiftTimesText =>
      'Stuurt ‘lift, 7:40 min’ naar de server van je groep, zonder naam of datum. Zo worden aankomsttijden voor iedereen beter.';
  String get joinShortBreaks => 'Korte pauzes tellen als skiën';
  String get joinShortBreaksText =>
      'Pauzes tot 5 minuten horen bij de afdaling ervoor. Afstanden en snelheden blijven gelijk.';
  String get keepScreenOn => 'Scherm aan laten';
  String get keepScreenOnText => 'Tijdens de opname. Kost duidelijk meer batterij.';
  String get reliability => 'Betrouwbaar opnemen';
  String get reliabilityOk => 'Alles is ingesteld.';
  String get about => 'Over de app, licenties en kaarten';
  String version(String v) => 'Versie $v';
  String get demoOn => 'Demodag aan. Houd de versie opnieuw ingedrukt om hem te beëindigen.';
  String get demoOff => 'Demodag uit.';

  // about
  String get aboutTitle => 'Over de app';
  String get aboutText =>
      'Ski Together is gratis, open source en zonder reclame. Je dagen blijven op deze telefoon en in de eigen back-up ervan. Alleen een groep waar je aan meedoet ziet waar je bent, en de server daarvan bewaart geen spoor van je dag.';
  String get aboutData => 'Kaartgegevens';
  String get aboutLicenses => 'Open-sourcelicenties';
  List<(String, String, String)> get dataSources => const [
    (
      'OpenStreetMap-bijdragers',
      'Liften, pistes en kaart, ODbL',
      'https://www.openstreetmap.org/copyright',
    ),
    ('OpenSkiMap', 'Bewerkte skigegevens, ODbL', 'https://openskimap.org'),
    ('OpenFreeMap en OpenMapTiles', 'Achtergrondkaart', 'https://openfreemap.org'),
    (
      'Terrain Tiles',
      'Hoogtes van Mapzen, SRTM, EU-DEM en anderen',
      'https://github.com/tilezen/joerd/blob/master/docs/attribution.md',
    ),
    (
      'Mapterhorn',
      'Terreinhoogtes voor de helling, uit open data van veel landen',
      'https://mapterhorn.com/attribution',
    ),
  ];
  String get linkFailed => 'De pagina kon niet worden geopend.';

  // first start
  String get welcome => 'Ski je alleen of samen?';
  String get solo => 'Alleen ik';
  String get soloText => 'Mijn afdalingen en liften opnemen';
  String get withFriends => 'Met vrienden';
  String get withFriendsText => 'Elkaar op de kaart zien';
  String get friendsName => 'Hoe noemen je vrienden je?';

  // asked when Start is pressed
  Map<RecordingIssue, String> get askTitles => const {
    RecordingIssue.locationPermission: 'Je locatie tekent je spoor',
    RecordingIssue.preciseLocation: 'Je exacte locatie is nodig',
    RecordingIssue.locationServiceOff: 'Locatie staat uit',
  };
  Map<RecordingIssue, String> get askTexts => const {
    RecordingIssue.locationPermission:
        'Alleen jij ziet die, en een groep als je aan een groep meedoet.',
    RecordingIssue.preciseLocation:
        'De globale zit er een kilometer of meer naast, zo kan je dag niet worden opgenomen.',
    RecordingIssue.locationServiceOff: 'Zet locatie aan op deze telefoon om op te nemen.',
  };
  String get keepTitle => 'Blijven opnemen met het scherm uit';
  String get keepText =>
      'Telefoons stoppen graag apps in je zak. Sta dit toe, zodat je dag compleet is.';
  String get prepareTitle => 'Klaar voor de piste';
  String get prepareText => 'Doe dit nu, dan houd je bij de lift je handschoenen aan.';
  Map<RecordingIssue, String> get prepareSteps => const {
    RecordingIssue.locationPermission:
        'Locatie, om je spoor te tekenen en liften en afdalingen te herkennen',
    RecordingIssue.preciseLocation: 'Exacte locatie, om liften en pistes te onderscheiden',
    RecordingIssue.locationServiceOff: 'Locatie ingeschakeld',
    RecordingIssue.notificationPermission: 'Meldingen, zodat je ziet of de opname loopt',
    RecordingIssue.batteryOptimization:
        'Geen batterijbeperking, om door te gaan met het scherm uit',
    RecordingIssue.backgroundLocation:
        'Locatie altijd, om door te gaan als je telefoon de app sluit',
    RecordingIssue.batterySaver: 'Energiebesparing uit, om door te gaan met het scherm uit',
  };
  String get allow => 'Toestaan';

  // how it works
  String get howTitle => 'Hoe het werkt';
  List<(String, String)> get how => const [
    (
      'Wat wordt opgenomen',
      'Van Start tot Stop bewaart je telefoon ongeveer elke seconde waar je bent. Daaruit haalt de app afdalingen, liften en pauzes en koppelt ze aan de skikaart. Alles blijft op deze telefoon tot je het deelt of verwijdert. Staat de back-up van Android aan, dan brengt die je dagen naar je volgende telefoon, maar geen foto’s en geen groep.',
    ),
    (
      'Wie je ziet',
      'Niemand, tenzij je meedoet met een groep. Dan zien de leden je laatste locatie terwijl je opneemt. De server bewaart geen spoor van je dag en vergeet de groep als die stopt. Je kunt je altijd verbergen.',
    ),
    (
      'Zonder bereik',
      'Voor opnemen is geen internet nodig. Je vrienden staan waar ze het laatst waren, en zij zien jou weer zodra je bereik hebt.',
    ),
    (
      'Aankomsttijden',
      'De tijden komen eerst uit je eigen liftritten, dan uit die van groepen, dan uit kaartgegevens. Alleen de lift en de reistijd worden gedeeld, zonder je naam. Je kunt dat uitzetten.',
    ),
    ('Helling', 'Die komt uit terreinhoogtes en je eigen spoor. Dit zegt niets over lawinegevaar.'),
  ];
  String get howServer => 'Je eigen server';
  String get howServerText =>
      'De app en de server zijn open source. De server is één klein programma. Op de projectpagina staat hoe je hem instelt.';
  String get howServerOpen => 'Projectpagina openen';
  String offlineOffer(String area) => 'Kaart van $area opslaan?';
  String offlineOfferText(int mb) => 'Werkt offline, ongeveer $mb\u00A0MB';
  String get offlineKeep => 'Opslaan';
  String offlineLoading(String area) => 'Kaart van $area wordt opgeslagen';
  String offlineFailed(String area) => 'Kaart van $area niet opgeslagen';
  String get offlineFailedText => 'Probeer het opnieuw met een betere verbinding.';
  String get offlineFullText => 'De opslag van je telefoon is vol. Maak eerst wat ruimte vrij.';
  String get offlineTitle => 'Offline kaart';
  String offlineKept(int mb, String date) => '$mb\u00A0MB, opgeslagen op $date';
  String offlineKeepArea(String area, int mb) => 'Kaart van $area opslaan, $mb\u00A0MB';
  String get offlineNowhere => 'Open de app in een skigebied om de kaart ervan op te slaan.';
  String get offlineContents =>
      'Wegen, plaatsen, bos en water. De schaduw van het reliëf heeft verbinding nodig.';
  String get refresh => 'Vernieuwen';
  String get samsungTitle => 'Op Samsung-telefoons';
  String get samsungText =>
      'Stopt een dag toch te vroeg? Open de batterij-instellingen van je telefoon en voeg Ski Together toe aan de apps die nooit in de slaapstand gaan.';

  // piste map
  @override
  String get pisteMap => 'Pistekaart';
  @override
  String get normalMap => 'Gewone kaart';
  @override
  String pisteMapOf(String name) => 'Pistekaart van $name';
  @override
  String pisteMapText(String host, int mb) =>
      'Komt rechtstreeks van $host, ongeveer $mb\u00A0MB. Daarna werkt hij ook offline.';
  @override
  String get pisteMapLoad => 'Downloaden';
  @override
  String get pisteMapLoading => 'Wordt gedownload';
  @override
  String get pisteMapPreparing => 'Kaart wordt voorbereid';
  @override
  String get pisteMapMoved => 'Op de website van het skigebied staat hij niet meer op dit adres.';
  @override
  String get pisteMapPage => 'Pagina van het skigebied openen';
  @override
  String get pisteMapUnreadable =>
      'Deze telefoon kon het bestand niet openen. De gewone kaart werkt zoals altijd.';
  @override
  String get pisteMapNew => 'Deze pistekaart is nieuw. Locaties staan er nog niet op.';
  @override
  String pisteMapMissing(String names) => 'Niet op deze kaart: $names';
  @override
  String pisteMapCredits(String owner) => 'Pistekaart © $owner · posities © OpenStreetMap';
  @override
  String get pisteMapNotHere => 'Je bent niet op deze pistekaart.';
  @override
  String get pisteMapHold => 'Houd een lift of piste ingedrukt.';
  @override
  String get pisteMapRough => 'Hij is getekend, niet op schaal: locaties kloppen maar ongeveer.';

  // notifications
  String get noticeChannel => 'Opname';
  String get noticeChannelText => 'Te zien terwijl een skidag wordt opgenomen';
  String get noticePaused => 'Opname gepauzeerd';
  String get noticeNoGps => 'Opname loopt, wachten op gps';
  String get noticeNotRecording => 'Er wordt niets opgenomen';
  @override
  String get noticeBatterySaverText =>
      'Met het scherm uit wordt er niets opgenomen en zien je vrienden je niet. Tik om het uit te zetten.';
  @override
  String get noticeBatterySaverChannel => 'Energiebesparing';
  String get noticeSaveFailed => 'Opslaan lukt niet: maak opslag vrij';
  String get noticeStart => 'Je skidag wordt doorlopend opgeslagen';
  String noticeToTheTop(int minutes) => '~$minutes min tot boven';
  String get noticeAlmostUp => 'Bijna boven';
  String get noticeInterrupted => 'De opname is onderbroken';
  String get noticeInterruptedText =>
      'Je telefoon heeft de app gestopt. Tik hier om je dag voort te zetten.';
  String get noticeInterruptedChannel => 'Opname onderbroken';
  String get noticeStillPaused => 'Nog gepauzeerd. Verder opnemen?';
  String get noticeStillPausedText => 'Je bent weer onderweg.';
  String get noticeStillPausedChannel => 'Opname nog gepauzeerd';
  String get noticeSaved => 'Je dag is opgeslagen';
  String get noticeSavedText => 'De opname is vanzelf gestopt.';
  String get noticeSavedChannel => 'Dag opgeslagen';
  String noticeMeet(String? by, String? place, {required bool moved}) => switch ((by, place)) {
    (null, null) => moved ? 'Het afspreekpunt is verplaatst' : 'Nieuw afspreekpunt',
    (null, _) => moved ? 'Nieuw afspreekpunt: $place' : 'Afspreekpunt: $place',
    (_, null) =>
      moved ? '$by heeft het afspreekpunt verplaatst' : '$by heeft een afspreekpunt gekozen',
    (_, _) => moved ? '$by, nieuw afspreekpunt: $place' : '$by, afspreekpunt: $place',
  };
  String noticeMeetTime(String time) => 'Ongeveer $time voor jou';
  String get noticeMeetTap => 'Tik hier om het op de kaart te zien';
  String get noticeMeetChannel => 'Afspreekpunt';
  String get noticeMeetCancelled => 'Afspreekpunt geannuleerd';

  String noticeMessage(String by, MessageKind kind) => switch (kind) {
    MessageKind.waiting => '$by wacht op je',
    MessageKind.onBreak => '$by neemt pauze',
    MessageKind.goingOn => '$by gaat verder',
    MessageKind.comeToMe => '$by: kom naar mij',
    MessageKind.onMyWay => '$by komt eraan',
  };
  String get noticeMessageChannel => 'Berichten van de groep';
  String noticeHelp(String by) => '$by heeft hulp nodig';
  String get noticeHelpChannel => 'Hulproepen';
  String get noticeHelpNoPlace => 'Locatie nog onbekend. Tik hier voor meer.';
  String noticeHelpOver(String by) => 'De hulproep van $by is voorbij';
  String get noticeHelpOverChannel => 'Hulproep is voorbij';
  String get noticeHelpLost => 'Niemand ziet je hulproep meer';
  String get noticeHelpLostText => 'Bel 112 als je nog hulp nodig hebt.';
  // While nothing is recorded, the one notification of my own call for help.
  String get noticeMyHelpNotSent => 'Hulproep nog niet verzonden';
  String get noticeMyHelpNotSentText =>
      'Is het dringend, bel dan 112. Je vrienden horen het zodra er bereik is.';
  String noticeMyHelpSent(String time) => 'Hulproep om $time verzonden';
  String get noticeMyHelpSentText => 'Tik hier als het weer goed met je gaat.';
  String get noticeMyHelpOver => 'Je hulproep is voorbij';
  String get noticeMyHelpOverText => 'Je vrienden horen het zodra er bereik is.';
  String get noticeMyHelpInterrupted => 'Je hulproep is onderbroken';
  String get noticeMyHelpInterruptedText =>
      'Je telefoon heeft de app gestopt. Tik hier, dan gaat je hulproep door.';
  String get noticeMemberTap => 'Tik hier om te zien waar';
  String get noticeSkiTimeStarted => 'Opname gestart';
  String noticeSkiTimeStartedText(String from, String to) =>
      'Ingesteld van $from tot $to. Tik hier om je dag te zien.';
  String get noticeSkiTimeStartedChannel => 'Opname vanzelf gestart';
  String get noticeSkiTimeTap => 'Tik om op te nemen';
  String get noticeSkiTimeTapText => 'Je telefoon laat de app niet vanzelf starten.';
  String get noticeSkiTimeTapChannel => 'Herinnering om op te nemen';

  // recording by itself
  String get skiTimes => 'Vanzelf opnemen';
  String get skiTimesOff => 'Uit';
  String get everyDay => 'Elke dag';
  String skiTimesFromTo(Set<int> days, String from, String to) =>
      '${skiDays(days)} van $from tot $to';
  String skiTimesText(Set<int> days, String from, String to) =>
      '${skiTimesFromTo(days, from, to)}, ook als de app gesloten is.';
  String get skiTimesDays => 'Dagen';
  String get skiTimesFrom => 'Van';
  String get skiTimesTo => 'Tot';
  String get skiTimesLastDay => 'Laatste dag';
  String get skiTimesMissing => 'De app kan niet vanzelf starten';
  String skiTimesMissingText(String from) =>
      'Tot je dit toestaat, krijg je om $from een melding om op te tikken.';
  String get skiTimesMissingNoNotice => 'Tot je dit toestaat, druk je zelf op Start.';
  String get goodToKnow => 'Goed om te weten';
  List<String> skiTimesNotes(String to) => [
    'Na $to stopt de opname zodra je een uur niet hebt geskied en geen lift hebt genomen.',
    'Pauze en Stop werken zoals altijd. Na Stop start de opname die dag niet nog eens.',
    'Dagen zonder lift of afdaling worden niet bewaard.',
    'Tijdens de opname ziet je groep waar je bent.',
  ];
  String get skiTimesOffer => 'Morgen vanzelf starten?';
  String get skiTimesChoose => 'Tijden kiezen';
  String skiTimesToday(String from) => 'Start vanzelf om $from';
  String get skiTimesTodayText => 'Druk op Start als je eerder wilt beginnen.';
  String get skipToday => 'Vandaag niet';
  String get skiTimesSkipped => 'Start vandaag niet vanzelf';
  String get skiTimesSkippedText => 'Je kunt nog steeds op Start drukken.';
  String startAfterAll(String from) => 'Toch om $from starten';
  String skiTimesTomorrow(String from) => 'Start morgen vanzelf om $from';
  String skiTimesNext(int weekday, String from) =>
      'Start ${weekdayNames[weekday - 1]} vanzelf om $from';

  // quick messages and help
  String get messageTitle => 'Laat het je vrienden weten';
  Map<MessageKind, String> get messages => const {
    MessageKind.waiting: 'Ik wacht op je',
    MessageKind.onBreak: 'Ik neem pauze',
    MessageKind.goingOn: 'Ik ga verder',
    MessageKind.comeToMe: 'Kom naar mij',
    MessageKind.onMyWay: 'Ik kom eraan',
  };
  String get messageSent => 'Verzonden naar je vrienden';
  String get helpTitle => 'Hulp vragen';
  String call(String number) => '$number bellen';
  String get helpPosition => 'Je locatie om voor te lezen';
  String get helpNoPosition => 'Je locatie wordt gezocht…';
  String north(String degrees) => 'Noord $degrees°';
  String south(String degrees) => 'Zuid $degrees°';
  String east(String degrees) => 'Oost $degrees°';
  String west(String degrees) => 'West $degrees°';
  String helpHeight(String height) => 'Hoogte $height';
  String helpAccuracy(String metres) => 'Op $metres nauwkeurig';
  String helpPositionOld(String ago) => 'Je was hier $ago';
  String get helpFriends => 'Je vrienden';
  String get helpHold => 'Houd ingedrukt om hulp te vragen';
  String get helpFriendsText =>
      'Vrienden die opnemen of de app open hebben, zien waar je bent, als jullie allebei bereik hebben. De hulpdiensten worden niet gebeld.';
  String get helpNotSent => 'Nog niet verzonden';
  String get helpNotSentText =>
      'Je vrienden weten het nog niet. Je telefoon blijft het proberen tot er bereik is. Is het dringend, bel dan 112.';
  String get helpNotSentKeepOpen =>
      'Je vrienden weten het nog niet. Houd de app open en het scherm aan tot je hulproep verzonden is. Is het dringend, bel dan 112.';
  String helpSent(String time) => 'Verzonden om $time';
  String get helpNoAnswer => 'Nog geen antwoord. Is het dringend, bel dan 112.';
  String get helpNoPlaceSent =>
      'Je telefoon weet nog niet waar je bent. Houd deze pagina open tot dat wel zo is.';
  String get helpNoPlaceYet =>
      'Je telefoon weet nog niet waar je bent. Zodra dat wel zo is, zien je vrienden het ook.';
  String get helpMoveKeepOpen =>
      'Als je je verplaatst, zien je vrienden dat alleen zolang deze pagina open is.';
  String get helpLost => 'Niemand ziet je hulproep meer';
  String get helpLostText =>
      'Je zit niet meer in de groep, of de groep is afgelopen. Heb je nog hulp nodig, bel dan 112.';
  String get helpOver => 'Het gaat weer goed';
  String friendNeedsHelp(String ago) => 'Heeft hulp nodig, gevraagd $ago';
  String emergencyNumber(EmergencyNumber number) => switch (number) {
    EmergencyNumber.mountainRescue => 'Bergredding in Oostenrijk',
    EmergencyNumber.europe => 'Noodnummer in heel Europa',
  };
  String callFailed(String number) => 'De telefoon-app ging niet open. Bel zelf $number.';
  String skiPatrol(String area) => 'Pistehulp $area';
  String skiPatrolOwn(String area) => 'Pistehulp $area, jouw nummer';
  String get patrolHours => 'De pistehulp is er zolang de liften draaien. Bel anders 112.';
  String patrolSource(String month) =>
      'Nummer van de site van het skigebied, gecontroleerd in $month.';
  String patrolOld(String ago) => 'Dit is de pistehulp van de plek waar je $ago was.';
  String get patrolAdd => 'Nummer van de pistehulp toevoegen';
  String get patrolOther => 'Staat er een ander nummer op het bord?';
  String get patrolChange => 'Je nummer wijzigen';
  String get patrolNumber => 'Nummer';
  String get patrolHint => 'Zoals op het bord';
  String get patrolNote =>
      'Met het landnummer, zoals +43, werkt het ook met een simkaart uit een ander land. Het blijft op deze telefoon en is er ook zonder bereik.';
  String get youCalledForHelp => 'Je hebt om hulp gevraagd';
  String get helpWhere => 'Locatie';
  String get helpWhereUnknown => 'De telefoon kent zijn locatie niet. Probeer te bellen.';
  String get youAreOnYourWay => 'Je hebt gezegd dat je onderweg bent';
  String youSaid(String message) => 'Jij: $message';
  String get takeBack => 'Intrekken';
}

class RouteTextsNl extends RouteTexts {
  const RouteTextsNl();

  // planning
  String get plan => 'Route plannen';
  String get tapGoal => 'Tik aan waar je heen wilt';
  String get tapStart => 'Tik aan waar je begint';
  String get tapNext => 'Tik aan waar je daarna heen gaat';
  String get start => 'Start';
  String get savedRoutes => 'Opgeslagen routes';
  String get nothingHere =>
      'Hier is niets. Tik op een lift, een piste of een hut, of houd een andere plek ingedrukt.';
  String get full => 'Deze route is lang genoeg.';
  String down(String lift) => '$lift omlaag';
  String about(String duration, String until) => 'ongeveer $duration, tot\u00A0$until';
  String hard(String distance, Difficulty hardest, {required bool ungroomed}) =>
      '$distance ${S.pisteKind(hardest, ungroomed: ungroomed)}';

  // saving and sharing
  String get share => 'Delen met de groep';
  String get shareTitle => 'Route delen';
  String get save => 'Opslaan';
  String get saveTitle => 'Route opslaan';
  String get onlyMe => 'Alleen voor mij';
  String get name => 'Naam';
  String get nameDefault => 'Onze route';
  String get setOff => 'Wanneer begin je?';
  String get now => 'Nu';
  String get otherTime => 'Andere tijd';
  String tomorrow(String time) => 'Morgen $time';
  String get groupEndsBefore => 'De groep stopt eerder.';
  String get shared => 'Iedereen in de groep ziet de route nu.';
  String get everybody => 'Iedereen';
  String get onlyNear => 'Alleen wie bij je in de buurt is';
  String who(List<String> names) =>
      names.length <= 3 ? S.listOf(names) : '${names.length} personen';
  String shareWith(String who) => 'Delen met $who';
  String sharedWith(String who) => 'Gedeeld met $who.';
  String get saved => 'Route opgeslagen.';
  String get deleteTitle => 'Deze route verwijderen?';
  String get deleteKeep => 'Behouden';

  // on the way
  String next(String name) => 'Hierna: $name';
  String last(String name) => 'Laatste: $name';
  String first(String name) => 'Start: $name';
  String until(String name, String time) => '$name, tot\u00A0$time';
  String get done => 'Route klaar';
  String get theEnd => 'Einde';
  String get loading => 'De weg zoeken';
  String get unknown => 'Nog niet op je skikaart';
  String get remove => 'Route verwijderen';
  String get removed => 'Route verwijderd.';
  String get removeMine => 'Van mijn kaart verwijderen';
  String get removedMine => 'Alleen van jouw kaart verwijderd.';
  String get removeForAll => 'Voor iedereen verwijderen';
  String get everybodyHasIt => 'Iedereen in de groep heeft hem.';
  String get showGroups => 'Route van de groep tonen';
  String get passed => 'Gedaan';

  // the way to a hut, lift or piste
  String get here => 'Route hierheen';
  String get addStop => 'Stop toevoegen';
  String get addHere => 'Toevoegen';
  String get changeStart => 'Start wijzigen';
  String get replaced => 'De route is vervangen.';
  String get added => 'Aan de route toegevoegd.';
  String get changedMine => 'Alleen op jouw kaart gewijzigd.';
  String get shareChanged => 'Delen';
  String get endsThere => 'De route eindigt daar al.';
  String get savePlace => 'Deze plek opslaan';
  String get savePlaceTitle => 'Plek opslaan';
  String get deletePlace => 'Deze plek verwijderen';
  String get placeDeleted => 'Plek verwijderd.';

  // back to the others
  String get backToGroup => 'Terug naar de groep';
  String get backToRoute => 'Terug naar de route';
  String get catchThem => 'Hier haal je ze in';
  String get goOnFrom => 'Hier ga je verder';
  String get theGroup => 'De groep';
  String get noWayBack => 'Geen weg terug gevonden. Klopt je locatie?';
  String onPiste(String piste) => 'Op ${TextsNl._piste(piste)}';
  String pisteStart(String piste) => 'Begin van ${TextsNl._piste(piste)}';
  String pisteEnd(String piste) => 'Einde van ${TextsNl._piste(piste)}';
  String get walk => 'Te voet';
  String onFoot(String distance) => '$distance te voet';
}
