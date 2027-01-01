// ignore_for_file: annotate_overrides
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../route/route_strings.dart';
import '../strings.dart';

/// Italian. Short and informal ("tu").
class TextsIt extends Texts {
  const TextsIt();

  // changing a day
  String get notesTitle => 'Nota e foto';
  String get noteTitle => 'La tua nota';
  String get noteAdd => 'Scrivi una nota';
  String get noteEdit => 'Modifica la nota';
  String get noteHint => 'Cosa ha reso speciale la giornata?';
  String get photosAdd => 'Aggiungi foto';
  String get photosFailed => 'Non è stato possibile aggiungere le foto. Riprova.';
  String photo(int n, int all) => 'Foto $n di $all';
  String get photoDelete => 'Elimina foto';
  String get photoDeleted => 'Foto eliminata';
  String get shareDay => 'Condividi questa giornata';
  String get sharePicture => 'Condividi l’immagine';
  String get edit => 'Modifica';
  String get cutTitle => 'Accorcia';
  String get cutText =>
      'Quello che tagli resta sul telefono. Puoi recuperarlo qui in ogni momento.';
  String get cutStart => 'Inizio';
  String get cutEnd => 'Fine';
  String get cutWhole => 'Tutta la registrazione';
  String get minuteEarlier => 'un minuto prima';
  String get minuteLater => 'un minuto dopo';
  String get splitTitle => 'Dividi in due';
  String get splitText => 'Ne escono due giornate, ognuna con i suoi numeri.';
  String get splitAt => 'Inizio della seconda parte';
  String get splitSave => 'Dividi qui';
  String get joinTitle => 'Unisci';
  String get joinText => 'Quale registrazione di questa giornata ne fa parte?';
  String get undo => 'Annulla';
  String get dayCut => 'Salvato';
  String get daySplit => 'Ora sono due giornate';
  String get dayJoined => 'Ora è una sola giornata';
  String get dayDeleted => 'Giornata eliminata';
  String get binTitle => 'Cestino';
  String binText(int days) =>
      'Le giornate eliminate restano qui per $days giorni. Poi spariscono per sempre.';
  String keptUntil(String date) => 'Resta fino a $date';
  String get bringBack => 'Ripristina';
  String get dayBack => 'La giornata è tornata';
  String get deleteForGood => 'Elimina per sempre';
  String get deleteForGoodTitle => 'Eliminare per sempre questa giornata?';
  String get editFailed => 'Non ha funzionato. Non è cambiato nulla.';

  // backup
  String get backupTitle => 'Backup';
  String get backupNever => 'Ancora nessun backup';
  String backupSaved(String date) => 'Ultimo backup: $date';
  String get backupText =>
      'Tutte le giornate con le foto, le impostazioni e i percorsi in un solo file. Salvalo dove vuoi. Il ripristino non cancella mai una giornata.';
  String get backupSave => 'Salva backup';
  String get backupRestore => 'Ripristina backup';
  String get gpxSaveAll => 'Salva tutte le giornate in GPX';
  String get backupDone => 'Backup salvato.';
  String get gpxSaved => 'Giornate salvate in GPX.';
  String get backupFailed => 'Non ha funzionato. C’è abbastanza spazio libero?';
  String get backupTooNew =>
      'Questo backup viene da una versione più recente. Prima aggiorna l’app.';

  // tabs
  String get tabTogether => 'Insieme';
  String get tabDay => 'Giornata';
  String get tabHistory => 'Cronologia';

  // common
  String get cancel => 'Annulla';
  String get notNow => 'Non ora';
  String get continueOn => 'Continua';
  String get save => 'Salva';
  String get close => 'Chiudi';
  String get done => 'Fatto';
  String get next => 'Avanti';
  String get back => 'Indietro';
  String get you => 'Tu';
  String get youObject => 'te';
  String get tryAgain => 'Riprova';
  String get settings => 'Impostazioni';
  String get lessThanAMinute => 'meno di 1 min';
  String get justNow => 'proprio ora';
  String ago(String span) => '$span fa';
  List<String> get months => const [
    'gennaio',
    'febbraio',
    'marzo',
    'aprile',
    'maggio',
    'giugno',
    'luglio',
    'agosto',
    'settembre',
    'ottobre',
    'novembre',
    'dicembre',
  ];
  String monthTitle(int month) => const [
    'Gennaio',
    'Febbraio',
    'Marzo',
    'Aprile',
    'Maggio',
    'Giugno',
    'Luglio',
    'Agosto',
    'Settembre',
    'Ottobre',
    'Novembre',
    'Dicembre',
  ][month - 1];
  String date(DateTime day, {required bool withYear}) =>
      '${weekdays[day.weekday - 1]} ${day.day} ${months[day.month - 1]}${withYear ? ' ${day.year}' : ''}';
  String get decimalPoint => ',';
  String daysAgo(int n) => ago(dayCount(n));
  String listOf(List<String> names) => names.length < 2
      ? names.join()
      : '${names.sublist(0, names.length - 1).join(', ')} e ${names.last}';
  String get tonight => 'stanotte';
  String get tomorrowNight => 'domani notte';
  String weekdayNight(int weekday) => '${weekdayNames[weekday - 1]} notte';
  List<String> get weekdayNames => const [
    'lunedì',
    'martedì',
    'mercoledì',
    'giovedì',
    'venerdì',
    'sabato',
    'domenica',
  ];
  List<String> get weekdays => const ['lun', 'mar', 'mer', 'gio', 'ven', 'sab', 'dom'];

  // recording
  String get start => 'Avvia';
  String get resume => 'Riprendi';
  String get pause => 'Pausa';
  String get stop => 'Stop';
  String get stopTitle => 'Terminare questa giornata?';
  String get stopText => 'Viene salvata nella cronologia. Puoi ricominciare quando vuoi.';
  String get stopConfirm => 'Termina e salva';
  String get stopKeep => 'Continua a registrare';
  String get recording => 'Registrazione';
  String get paused => 'In pausa';
  String pausedSince(String time) => 'In pausa dalle $time';
  String get pausedText => 'Non viene registrato nulla.';
  String get saveFailed => 'Impossibile salvare la tua giornata';
  String get saveFailedText =>
      'La memoria del telefono è probabilmente piena. Elimina qualcosa, l’app continua a provare.';
  String get noGps => 'In attesa del GPS';
  String recordingSince(String time) => 'Registrazione dalle $time';

  // problems with recording
  String get fix => 'Risolvi';
  String get later => 'Più tardi';
  Map<RecordingIssue, String> get issueTitles => const {
    RecordingIssue.locationPermission: 'La posizione non è consentita',
    RecordingIssue.preciseLocation: 'È consentita solo la posizione approssimativa',
    RecordingIssue.locationServiceOff: 'La posizione è disattivata',
    RecordingIssue.notificationPermission: 'Le notifiche sono disattivate',
    RecordingIssue.batteryOptimization: 'Il risparmio batteria può fermare la registrazione',
    RecordingIssue.backgroundLocation: 'La posizione non è sempre consentita',
    RecordingIssue.batterySaver: 'Il risparmio energetico è attivo',
  };
  String get notAllAllowed => 'Manca ancora qualche autorizzazione';
  Map<RecordingIssue, String> get issueTexts => const {
    RecordingIssue.locationPermission: 'Senza la tua posizione non si può registrare nulla.',
    RecordingIssue.preciseLocation:
        'Così la tua giornata non si può registrare. La posizione sbaglia di un chilometro o più.',
    RecordingIssue.locationServiceOff:
        'Finché la posizione è disattivata, non viene registrato nulla.',
    RecordingIssue.notificationPermission:
        'Non vedi né se la registrazione è attiva, né i nuovi punti d’incontro.',
    RecordingIssue.batteryOptimization:
        'A schermo spento può mancare una parte della tua giornata.',
    RecordingIssue.backgroundLocation:
        'Se il telefono chiude l’app, la registrazione non riprende da sola.',
    RecordingIssue.batterySaver: 'Con il risparmio energetico e lo schermo spento non viene registrato nulla e gli amici non ti vedono.',
  };

  // live numbers
  String get speed => 'Velocità';
  String get maxSpeed => 'Velocità max';
  String get avgSpeed => 'Media';
  String get now => 'Ora';
  String get steepness => 'Pendenza';
  String get steepest => 'Pendenza max';
  String get average => 'Media';
  String get altitude => 'Quota';
  String get highest => 'Quota max';
  String get lowest => 'Quota min';
  String get skiDistance => 'Sugli sci';
  String get liftDistance => 'In impianto';
  String get totalDistance => 'Totale';
  String get descentLabel => 'Dislivello';
  String downBy(String height) => '$height in discesa';
  String upBy(String height) => '$height in salita';
  String get ascent => 'Salita';
  String get vertical => 'Dislivello';
  String get length => 'Lunghezza';
  String get time => 'Tempo';
  String get skiing => 'Sugli sci';
  String get lifts => 'Impianti';
  String get rest => 'Pausa';
  String get skiDay => 'Giornata di sci';
  String get runs => 'Discese';
  String get topIn => 'In cima tra';

  // my day
  String get dayIdleTitle => 'Quando vuoi';
  String get dayIdleText =>
      'Tocca Avvia al primo impianto. Discese, impianti e pause vengono riconosciuti da soli, anche fuori pista.';
  String get dayTimeline => 'La tua giornata';
  String get dayEmpty => 'Qui compare il tuo primo impianto o la tua prima discesa.';
  String get showDay => 'Mostra questa giornata';
  String get breaks => 'Pause';
  String get earlier => 'Prima';
  String get laterOn => 'Dopo';
  String get segmentRun => 'Discesa';
  String get segmentLift => 'Impianto';
  String get segmentRest => 'Pausa';
  String get segmentWait => 'Pausa / attesa';
  String get offPiste => 'Fuori pista';

  // history
  String get historyEmptyTitle => 'Ancora nessuna giornata';
  String get historyEmptyText =>
      'Le giornate che registri restano qui, su questo telefono. Vieni da un’altra app o da un altro telefono? Salva lì le tue giornate in GPX o come backup e portale con te.';
  String get importDays => 'Importa giornate';
  String season(int startYear) => 'Stagione $startYear/${(startYear + 1) % 100}';
  String get allSeasons => 'Tutte';
  String get bests => 'Record';
  String get bestDay => 'Dislivello massimo';
  String get fastestRun => 'Discesa più veloce';
  String get longestRun => 'Discesa più lunga';
  String get steepestRun => 'Discesa più ripida';
  String get days => 'Giorni';
  String dayCount(int n) => n == 1 ? '1 giorno' : '$n giorni';
  String runCount(int n) => n == 1 ? '1 discesa' : '$n discese';
  String liftCount(int n) => n == 1 ? '1 impianto' : '$n impianti';
  String get imported => 'Importata';
  String get undoImport => 'Annulla';
  String get importReading => 'Lettura delle tue giornate';
  String importProgress(int done, int total) => '$done file su $total';
  String importDone(ImportResult r) {
    final fresh = r.imported + r.extended > 0;
    final known = r.duplicates;
    if (!fresh && known == 0) return 'Nessuna giornata di sci in questi file.';
    if (!fresh) {
      return known == 1 ? 'Questa giornata c’era già.' : 'Tutte le $known giornate c’erano già.';
    }
    return '${[if (r.imported > 0) '${dayCount(r.imported)} in più', if (r.extended > 0) '${dayCount(r.extended)} più lunghi', if (known > 0) known == 1 ? '1 c’era già' : '$known c’erano già'].join(', ')}.';
  }

  String importUnreadable(List<String> files) {
    final more = files.length - 3;
    return 'Non leggibili: ${files.take(3).join(', ')}${more > 0 ? ' e altri $more' : ''}';
  }

  String get importFailed =>
      'Impossibile leggere i file. Scegli file GPX o uno zip che li contiene.';
  String get avgSkiSpeed => 'Velocità media sugli sci';
  String get liftDistanceLong => 'Distanza in impianto';
  String get totalDistanceLong => 'Distanza totale';
  String get highestPoint => 'Punto più alto';
  String get lowestPoint => 'Punto più basso';
  String get steepestPart => 'Tratto più ripido';
  String get avgSlope => 'Pendenza media sugli sci';
  String over(String length) => 'Su $length';
  String get rename => 'Rinomina';
  String get renameTitle => 'Nome di questa giornata';
  String get share => 'Condividi in GPX';
  String get shareFailed => 'La condivisione non è riuscita. Riprova.';
  String get delete => 'Elimina';
  String get sessionMissing => 'Impossibile aprire questa giornata.';
  String get more => 'Altro';
  String get colorBySpeed => 'Velocità';
  String get colorBySteepness => 'Pendenza';
  String get chartTitle => 'Andamento della giornata';
  String get chartAltitude => 'Quota';
  String get chartSpeed => 'Velocità';
  String get chartByDistance => 'Distanza';
  String get chartByTime => 'Tempo';
  String get fastRide => 'Tratto più veloce';
  String get fastRideText =>
      'Da 100 m in su è la velocità media. Tocca una riga per vederla sulla mappa.';
  String get wholeDay => 'Tutta la giornata';
  String get numbers => 'Numeri';
  String get recordTime => 'Tempo totale';
  String get showOnMap => 'Mostra sulla mappa';

  // a day in detail
  String get runsAndLifts => 'Discese e impianti';
  String get momentSlider => 'Momento sulla mappa';
  String get largerMap => 'Ingrandisci la mappa';
  String get smallerMap => 'Riduci la mappa';
  String get replayStart => 'Riproduci';
  String get replayPause => 'Pausa';
  String get replaySpeed => 'Velocità di riproduzione';
  String get runParts => 'Piste di questa discesa';
  String partSteepness(String average, String steepest) => 'Pendenza $average, max $steepest';
  String upTo(String speed) => 'max $speed';
  String onAverage(String speed) => 'media $speed';

  // map
  String get locateMe => 'Vai alla mia posizione';
  String get search => 'Cerca sulla mappa';
  String get searchHint => 'Impianto, pista, rifugio';
  String get searchClear => 'Cancella';
  String get searchNothing => 'Sulla tua mappa non c’è nulla con questo nome.';
  Map<FindKind, String> get findKinds => const {
    FindKind.hut: 'Rifugi',
    FindKind.toilets: 'Bagni',
    FindKind.lift: 'Impianti',
    FindKind.piste: 'Piste',
    FindKind.own: 'Il mio posto',
  };
  String get fitAll => 'Mostra tutti';
  String get layers => 'Vista della mappa';
  String get colorPistes => 'Colora le piste per';
  String get byDifficulty => 'Difficoltà';
  String get bySteepness => 'Pendenza';
  String get fadeHarder => 'Sbiadisci le piste troppo difficili per me';
  String get showSkiRoutes => 'Itinerari sciistici';
  String get steepnessNote => 'Pendenza della pista, non il rischio di valanghe.';
  String get steepnessColorsTitle => 'Colori della pendenza';
  Map<SteepnessColors, String> get steepnessColors => const {
    SteepnessColors.greenToRed: 'Dal verde al rosso',
    SteepnessColors.blueToRed: 'Dal blu al rosso, anche per chi è daltonico',
    SteepnessColors.yellowToViolet: 'Dal giallo al viola',
    SteepnessColors.blues: 'Tonalità di blu',
    SteepnessColors.grayToRed: 'Solo i tratti ripidi in rosso',
  };
  String get noPosition =>
      'La tua posizione non è ancora nota. Esci all’aperto o aspetta un attimo.';
  String get mapOffline => 'Nessuna connessione. Impianti e piste dell’ultima volta.';
  String get mapMissing => 'Nessuna connessione. Mancano ancora impianti e piste.';
  String get mapLoading => 'Caricamento di impianti e piste';

  // friends
  String get pausedSharing => 'Posizione nascosta';
  String sittingOut(String since) => 'Non scia dalle $since';
  String get noPositionYet => 'Ancora nessuna posizione';
  // A lift without a name is called by its type: "Seggiovia".
  String onLift(String name) => liftTypes.containsValue(name) ? onALift : 'Sull’impianto $name';
  String get onALift => 'Su un impianto';
  String skiingOn(String name) => 'Scia ${_on(name)}';

  /// "la pista 11"; a name stays as it is.
  static String _piste(String name) => _with('la ', 'le ', '', name);

  /// "sulla pista 11", "su Traverse".
  static String _on(String name) => _with('sulla ', 'sulle ', 'su ', name);

  /// "della pista 11", "di Traverse".
  static String _of(String name) => _with('della ', 'delle ', 'di ', name);

  static String _with(String one, String many, String named, String name) => switch (name) {
    _ when name.startsWith('Pista ') => '${one}p${name.substring(1)}',
    _ when name.startsWith('Piste ') => '${many}p${name.substring(1)}',
    _ => '$named$name',
  };
  String get skiingOff => 'Scia fuori pista';
  String get takingBreak => 'In pausa';
  String takingBreakSince(String min) => 'In pausa da $min';
  String seen(String ago) => 'Ultima posizione $ago';
  String at(String name, String time) => '$name alle $time';
  String since(String name, String time) => '$name dalle $time';
  String get distance => 'Distanza';
  String get lastPlace => 'Ultimo luogo noto';
  String ifTheyStayOn(String piste) => 'Se resta ${_on(piste)}';
  String get ifTheyGoOn => 'Se riparte presto';
  String get ifTheyTurnOff => 'Se svolta prima';
  String get meetThere => 'Troviamoci lì';
  String get toTheTop => 'alla cima';
  String get toTheBottom => 'al fondo';
  String probablyAt(String place) => 'Probabilmente qui: $place';
  String standingOnLift(String name) => '${onLift(name)}, senza muoversi';
  String stoppedOn(String piste) => 'In sosta ${_on(piste)}';
  String estimatedSince(String ago) => 'Ultima posizione $ago, stima';
  String lastSeen(String ago) => 'Ultima posizione $ago';
  String lastSeenOn(String ago, String on) => 'Ultima posizione $ago: $on';
  String lastSeenBattery(String ago, int percent) =>
      'Ultima posizione $ago, batteria al $percent\u00A0%';
  @override
  String lastSeenBatterySaver(String ago) => 'Ultima posizione $ago, risparmio energetico attivo';
  @override
  String get silentGuess => 'Forse non c’è campo, o il risparmio energetico è attivo.';
  String get possibleAccident => 'Possibile incidente';
  String get possibleAccidentText =>
      'Il suo telefono ha sentito un forte colpo sugli sci e da allora non si è mosso. Forse chiamalo.';
  String away(String distance) => 'a $distance';
  String lowBattery(int percent) => 'Batteria $percent\u00A0%';
  String get youNotSharing => 'Tocca Avvia per farti vedere dagli amici';
  String get youNotSharingPaused => 'In pausa. Gli amici vedono dove hai fatto sosta.';
  String get showMe => 'Mostrami';
  String headCount(int n) => n == 1 ? 'Solo tu' : '$n persone';
  String get youPaused => 'Nessuno vede dove sei.';
  String get youSitOut => 'Per ora non scii. Gli altri si organizzano senza di te.';
  String get joinInAgain => 'Torna a sciare';
  String get alone => 'Non c’è ancora nessun altro. Invita i tuoi amici.';
  String offline(String ago) => 'Nessuna connessione. Ultimo aggiornamento $ago.';
  String get connecting => 'Connessione';

  // meeting
  String get whereToMeet => 'Dove ci troviamo?';
  String get meetHere => 'Troviamoci qui';
  @override
  String get whoIsHere => 'In questo punto';
  String get meetTitle => 'Buoni punti d’incontro';
  String get meetNote => 'I tempi sono stime, per le piste che ciascuno scia.';
  String meetShortWay(int people) => 'Poca strada per $people di voi';
  String get meetSearching => 'Cerco posti raggiungibili da tutti';
  String liftTop(String lift) => 'Stazione a monte $lift';
  String liftBottom(String lift) => 'Stazione a valle $lift';
  String pisteBottom(String piste) => 'Fondo ${_of(piste)}';
  String pistesMeet(String one, String other) => 'Dove ${_piste(one)} incontra ${_piste(other)}';
  String get meetHereTitle => 'Trovarsi qui?';
  String meetWithout(List<String> names) => 'Senza ${listOf(names)}: nessuna posizione aggiornata.';
  @override
  String myPlaceOld(String ago) => 'La tua posizione è di $ago.';
  String get meetWho => 'Chi viene?';
  String get meetTooFew => 'Scegli almeno due persone.';
  String meetHardPiste(
    String name,
    String distance,
    Difficulty hardest, {
    required bool ungroomed,
  }) => '$name deve sciare $distance su ${pisteKind(hardest, ungroomed: ungroomed)}.';
  String meetHardPisteYou(String distance, Difficulty hardest, {required bool ungroomed}) =>
      'Devi sciare $distance su ${pisteKind(hardest, ungroomed: ungroomed)}.';
  String meetNeedsLift(String name) => 'A $name serve un impianto che forse è già chiuso.';
  String get meetNeedsLiftYou => 'Ti serve un impianto che forse è già chiuso.';
  String get meetNeedLift => 'Ad alcuni serve un impianto che forse è già chiuso.';
  String get meetTimes => 'Quanto ci vuole';
  String get meetMoved => 'Punto d’incontro fissato.';
  String meetReplaceTitle(String old) => 'Sostituire “$old”?';
  String meetReplaceText(String place) => 'Il punto d’incontro sarà “$place”.';
  String get meetReplace => 'Sostituisci';
  String get meetKeep => 'Tieni';
  String youSki(Difficulty hardest) => 'Scii fino alle piste ${_colors(hardest)}';

  /// Of "le piste".
  static String _colors(Difficulty d) => switch (d) {
    Difficulty.novice => 'verdi',
    Difficulty.easy => 'blu',
    Difficulty.intermediate => 'rosse',
    _ => 'nere',
  };
  String get change => 'Cambia';
  String get meetNone =>
      'Nessun posto raggiungibile da tutti. Tieni premuto sulla mappa per sceglierne uno.';
  String get meetAnywhere => 'Ovunque';
  String get meetRestaurants => 'Ristoranti';
  String get meetNoRestaurant => 'Nessun ristorante raggiungibile sulla mappa.';
  String get meetPoint => 'Punto d’incontro';
  String meetBy(String name) => 'Fissato da $name';
  String get meetByYou => 'Fissato da te';
  String get meetClear => 'Rimuovi';
  String get meetOwnName => 'Nome del posto';
  String meetWait(String time) => 'Attesa più lunga $time';
  Map<PlaceKind, String> get placeKinds => const {
    PlaceKind.hut: 'Rifugio',
    PlaceKind.restaurant: 'Ristorante',
    PlaceKind.cafe: 'Caffè',
    PlaceKind.bar: 'Bar',
    PlaceKind.toilets: 'Bagni',
  };
  String placeAway(String time) => 'a $time da qui';
  String get placeHere => 'Sei qui';
  String noWay(OutOfReach why) => switch (why) {
    OutOfReach.startOffMap => 'Sei troppo lontano dagli impianti e dalle piste della tua mappa',
    OutOfReach.goalOffMap =>
      'Questo posto è troppo lontano dagli impianti e dalle piste della tua mappa',
    OutOfReach.notConnected => 'Da qui nessun impianto e nessuna pista porta lì',
  };
  String get alreadyThere => 'Sul posto';
  String get noRoute => 'Nessuna strada';

  // groups
  String get noGroupTitle => 'Scia con gli amici';
  String get noGroupText => 'Vedetevi a vicenda sulla mappa.';
  String lostGroupTitle(String name) => 'Non sei più in “$name”';
  String groupOverTitle(String name) => '“$name” è terminato';
  String get groupOverText => 'Nessuno ti vede più.';
  String get lostGroupText =>
      'Il gruppo è terminato, oppure un admin ti ha fatto uscire. Lì nessuno ti vede più.';
  String get createGroup => 'Crea gruppo';
  String get joinGroup => 'Unisciti a un gruppo';
  String get invite => 'Invita';
  String get inviteTitle => 'Invita amici';
  String get inviteText => 'Invia il link o fai scansionare il codice.';
  String get inviteShare => 'Invia invito';
  String inviteMessage(String link) => 'Vieni a sciare con me oggi: $link';
  String get inviteCopy => 'Copia link';
  String get copied => 'Link copiato.';
  String get groupName => 'Nome del gruppo';
  String groupOf(String name) => 'Gruppo di $name';
  String get otherServer => 'Usa un altro server';
  String get server => 'Server';
  String get serverHelp => 'Il tuo server, o quello di un amico.';
  String get serverInvalid => 'Scrivi un indirizzo come ski.example.org.';
  String serverFound(String name) => 'Collegamento a $name riuscito';
  String get createCode => 'Codice per nuovi gruppi';
  String get createCodeHelp => 'Questo server chiede un codice. Te lo dà chi lo gestisce.';
  String get duration => 'Per quanto';
  String get durationToday => 'Oggi';
  String get durationTomorrow => 'Domani';
  String durationDays(int n) => dayCount(n);
  String groupLasts(String night) => 'Fino a $night. Poi il gruppo termina da solo.';
  String get joinScan => 'Scansiona codice QR';
  String get joinOr => 'o';
  String get joinPaste => 'Incolla il link d’invito';
  String get joinInvalid =>
      'Questo non è un link d’invito. Chiedi di nuovo il link o il codice QR.';
  String get scanText => 'Inquadra il codice QR sull’altro telefono.';
  String get scanDenied =>
      'La fotocamera non è consentita. Consentila nelle impostazioni del telefono, o incolla il link.';
  String joinNamed(String group) => 'Unirti a “$group”?';
  String get joinConfirmTitle => 'Unirti a questo gruppo?';
  String get inviteOver => 'Questo invito non è più valido';
  String get inviteOverText => 'Chiedine uno nuovo ai tuoi amici.';
  String joinConfirmText(int members, String night) =>
      '${members == 1 ? '1 persona' : '$members persone'}, fino a $night';
  String get joinConfirmNote => 'Il gruppo vede dove sei mentre registri.';
  String joinLeavesOld(String name) => 'Lasci “$name”.';
  String get join => 'Unisciti';
  String get leaveGroup => 'Lascia il gruppo';
  String get leaveTitle => 'Lasciare questo gruppo?';
  String get leaveText => 'La tua posizione viene eliminata dal server. La registrazione continua.';
  String get leave => 'Lascia';
  String get sitOut => 'Fai una sosta più lunga';
  String get sitOutText => 'I punti d’incontro si scelgono senza di te. Resti sulla mappa.';
  String get hideMe => 'Nascondi la mia posizione';
  String get hideMeText => 'Nessuno vede dove sei. La registrazione continua.';
  String get admin => 'Admin';
  String get follower => 'Segue nel browser';
  String get leaveOut => 'Per ora non contare';
  String get leaveOutText =>
      'I punti d’incontro si scelgono senza questa persona. Resta sulla mappa.';
  String get countIn => 'Conta di nuovo';
  String get countInText => 'I punti d’incontro si scelgono di nuovo con questa persona.';
  String get makeAdmin => 'Rendi admin';
  String get dropAdmin => 'Non più admin';
  String get removeMember => 'Rimuovi dal gruppo';
  String removeTitle(String name) => 'Rimuovere $name dal gruppo?';
  String get removeText =>
      'Questa persona non vedrà più nessuno qui. Il link d’invito cambia, quello vecchio non vale più.';
  String get remove => 'Rimuovi';
  String get memberGone => 'Non più nel gruppo';
  String get editGroup => 'Modifica gruppo';
  String get lastsUntil => 'Quanto dura';
  String get dayEarlier => 'Un giorno in meno';
  String get dayLater => 'Un giorno in più';
  String get endGroup => 'Termina per tutti';
  String endTitle(String name) => 'Terminare “$name” per tutti?';
  String get endText => 'Nessuno vedrà più gli altri. Ognuno tiene le proprie registrazioni.';
  String groupEnds(String night) => 'Fino a $night';
  String groupError(String code) => switch (code) {
    'offline' => 'Nessuna connessione. Controlla il segnale e riprova.',
    'not_a_server' => 'A questo indirizzo non c’è un server di gruppi. Controlla come è scritto.',
    'incompatible' => 'Questo server usa un’altra versione. Aggiorna l’app o il server.',
    'wrong_create_code' => 'Il codice è sbagliato. Chiedi a chi gestisce il server.',
    'not_found' => 'Questo gruppo non esiste più. Chiedi un nuovo invito.',
    'group_full' => 'Questo gruppo è pieno.',
    'too_many_requests' => 'Troppi tentativi. Aspetta un minuto e riprova.',
    'member_gone' => 'Questa persona ha già lasciato il gruppo.',
    'not_admin' => 'Può farlo solo un admin del gruppo.',
    'unauthorized' => 'Non sei più in questo gruppo. Unisciti di nuovo con un invito.',
    'bad_request' => 'Il server non ha accettato. Controlla quello che hai scritto.',
    _ => 'Il server ha un problema. Riprova tra un attimo.',
  };

  // lifts and pistes
  Map<LiftType, String> get liftTypes => const {
    LiftType.chairLift: 'Seggiovia',
    LiftType.gondola: 'Cabinovia',
    LiftType.cableCar: 'Funivia',
    LiftType.mixedLift: 'Telemix',
    LiftType.funicular: 'Funicolare',
    LiftType.railway: 'Treno',
    LiftType.dragLift: 'Skilift',
    LiftType.tBar: 'Skilift ad ancora',
    LiftType.jBar: 'Skilift ad ancora',
    LiftType.platter: 'Skilift a piattello',
    LiftType.ropeTow: 'Manovia',
    LiftType.magicCarpet: 'Tapis roulant',
    LiftType.other: 'Impianto',
  };
  String get rideTime => 'Durata';
  String estimateSource(LiftEstimate e) => switch (e.source) {
    LiftEstimateSource.mine =>
      e.samples == 1 ? 'dalla tua salita' : 'dalle tue ${e.samples} salite',
    LiftEstimateSource.group => 'da ${e.samples} salite di gruppi',
    LiftEstimateSource.mapData => 'dai dati della mappa',
    LiftEstimateSource.guess => 'stimata dal tipo di impianto',
  };
  String rideTimeSource(LiftEstimate e) => 'Durata ${estimateSource(e)}';
  String get heightProfile => 'Profilo altimetrico';
  String seats(int n) => '$n posti';
  String persons(int n) => '$n persone';
  Map<Difficulty, String> get difficulties => const {
    Difficulty.novice: 'Principianti',
    Difficulty.easy: 'Facile',
    Difficulty.intermediate: 'Media',
    Difficulty.advanced: 'Difficile',
    Difficulty.expert: 'Molto difficile',
    Difficulty.extreme: 'Estrema',
    Difficulty.freeride: 'Itinerario sciistico',
    Difficulty.unknown: 'Non classificata',
  };
  // Of "la pista".
  Map<Difficulty, String> get difficultyColors => const {
    Difficulty.novice: 'Verde',
    Difficulty.easy: 'Blu',
    Difficulty.intermediate: 'Rossa',
    Difficulty.advanced: 'Nera',
  };

  /// After "su".
  @override
  String get simpleMode => 'Modalità semplice';
  @override
  String get simpleModeText => 'La modalità semplice mostra solo velocità massima e distanza.';
  @override
  String get showEverything => 'Tutto';
  @override
  String get whatIsShown => 'Cosa viene mostrato';
  @override
  String get chooseShown => 'Scegli cosa mostrare';
  @override
  String get shownOffer => 'Troppi numeri? Scegli cosa mostrare';
  @override
  String get shownHint => 'Tieni il dito su un elemento per nasconderlo';
  @override
  String get shownKept => 'Oppure scegli qui. Tutto viene comunque registrato.';
  @override
  String hidePart(String part) => 'Nascondi «$part»';
  @override
  String partHidden(String part) => '«$part» è nascosto. Lo riattivi nelle impostazioni.';
  @override
  String get shownDescent => 'Dislivello, discese e impianti';
  @override
  String get shownOnMap => 'Numeri sopra la mappa';
  @override
  String get slopeInPercent => 'Pendenza in percentuale';
  @override
  String get slopeInPercentText => '45° sono il 100%';
  @override
  String pisteKind(Difficulty d, {required bool ungroomed}) => switch (d) {
    Difficulty.novice => 'pista verde',
    Difficulty.easy => 'pista blu',
    Difficulty.intermediate => 'pista rossa',
    Difficulty.advanced => 'pista nera',
    Difficulty.expert => 'pista molto difficile',
    Difficulty.extreme => 'pista estrema',
    Difficulty.freeride when ungroomed => 'un itinerario sciistico non battuto',
    Difficulty.freeride => 'un itinerario sciistico che potrebbe non essere battuto',
    Difficulty.unknown => 'pista non classificata',
  };

  String pisteNumbers(List<String> refs) => 'Piste ${refs.join(', ')}';
  String pisteNumber(String ref) => 'Pista $ref';
  String get unnamedPiste => 'Pista senza nome';
  String junction(String pistes) => pistes.isEmpty ? 'Incrocio' : 'Incrocio $pistes';
  String get spot => 'Posto sulla mappa';
  String get steepnessAlong => 'Pendenza dalla cima al fondo';
  String get noProfile => 'Qui non ci sono dati di quota.';

  // settings
  String get yourName => 'Il tuo nome';
  String get nameMissing => 'Scrivi il tuo nome, così gli amici ti riconoscono.';
  String get yourColor => 'Il tuo colore';
  String colorNumber(int n) => 'Colore $n';
  String get hardestPiste => 'La pista più difficile che scii';
  String get hardestPisteText =>
      'Percorsi e punti d’incontro usano piste più difficili solo se non c’è un’altra strada.';
  String get askHardest => 'Quali piste ti piacciono?';
  String get askHardestText => 'Per percorsi e punti d’incontro. Puoi cambiarlo più tardi.';
  String upToPiste(Difficulty hardest) => 'Fino alle ${_colors(hardest)}';
  String get appearance => 'Aspetto';
  Map<ThemeChoice, String> get themes => const {
    ThemeChoice.system: 'Telefono',
    ThemeChoice.light: 'Chiaro',
    ThemeChoice.dark: 'Scuro',
  };
  String get language => 'Lingua';
  String get languageOfPhone => 'Come sul telefono';
  String get units => 'Unità';
  String get shareLiftTimes => 'Condividi i tempi degli impianti';
  String get shareLiftTimesText =>
      'Invia “impianto, 7:40 min” al server del tuo gruppo, senza nome né data. Così gli orari d’arrivo migliorano per tutti.';
  String get joinShortBreaks => 'Le pause brevi contano come sci';
  String get joinShortBreaksText =>
      'Le pause fino a 5 minuti fanno parte della discesa precedente. Lunghezze e velocità restano uguali.';
  String get keepScreenOn => 'Tieni lo schermo acceso';
  String get keepScreenOnText => 'Durante la registrazione. Consuma molta più batteria.';
  String get reliability => 'Registrazione affidabile';
  String get reliabilityOk => 'È tutto a posto.';
  String get about => 'Informazioni, licenze e dati';
  String version(String v) => 'Versione $v';
  String get demoOn => 'Giornata demo attiva. Tieni premuta di nuovo la versione per terminarla.';
  String get demoOff => 'Giornata demo terminata.';

  // about
  String get aboutTitle => 'Informazioni';
  String get aboutText =>
      'Ski Together è gratuita, open source e senza pubblicità. Le tue giornate restano su questo telefono e nel suo backup. Solo un gruppo a cui ti unisci vede dove sei, e il suo server non conserva la traccia della tua giornata.';
  String get aboutData => 'Dati della mappa';
  String get aboutLicenses => 'Licenze open source';
  List<(String, String, String)> get dataSources => const [
    (
      'Collaboratori di OpenStreetMap',
      'Impianti, piste e mappa, ODbL',
      'https://www.openstreetmap.org/copyright',
    ),
    ('OpenSkiMap', 'Dati sciistici elaborati, ODbL', 'https://openskimap.org'),
    ('OpenFreeMap e OpenMapTiles', 'Mappa di sfondo', 'https://openfreemap.org'),
    (
      'Terrain Tiles',
      'Quote da Mapzen, SRTM, EU-DEM e altri',
      'https://github.com/tilezen/joerd/blob/master/docs/attribution.md',
    ),
    (
      'Mapterhorn',
      'Quote del terreno per la pendenza, da dati aperti di molti Paesi',
      'https://mapterhorn.com/attribution',
    ),
  ];
  String get linkFailed => 'Impossibile aprire la pagina.';

  // first start
  String get welcome => 'Scii per conto tuo o in compagnia?';
  String get solo => 'Solo io';
  String get soloText => 'Registrare le mie discese e gli impianti';
  String get withFriends => 'Con gli amici';
  String get withFriendsText => 'Vedersi a vicenda sulla mappa';
  String get friendsName => 'Come ti chiamano gli amici?';

  // asked when Start is pressed
  Map<RecordingIssue, String> get askTitles => const {
    RecordingIssue.locationPermission: 'La tua posizione disegna la traccia',
    RecordingIssue.preciseLocation: 'Serve la tua posizione esatta',
    RecordingIssue.locationServiceOff: 'La posizione è disattivata',
  };
  Map<RecordingIssue, String> get askTexts => const {
    RecordingIssue.locationPermission: 'La vedi solo tu, e un gruppo se ti unisci a uno.',
    RecordingIssue.preciseLocation: 'Quella approssimativa sbaglia di un chilometro o più, così la tua giornata non si può registrare.',
    RecordingIssue.locationServiceOff: 'Attivala su questo telefono per registrare.',
  };
  String get keepTitle => 'Registra anche a schermo spento';
  String get keepText =>
      'I telefoni tendono a fermare le app in tasca. Consentilo, così la tua giornata è completa.';
  String get prepareTitle => 'Preparati per le piste';
  String get prepareText => 'Fallo adesso, così all’impianto tieni i guanti.';
  Map<RecordingIssue, String> get prepareSteps => const {
    RecordingIssue.locationPermission:
        'Posizione, per disegnare la traccia e riconoscere impianti e discese',
    RecordingIssue.preciseLocation: 'Posizione esatta, per distinguere impianti e piste',
    RecordingIssue.locationServiceOff: 'Posizione attivata',
    RecordingIssue.notificationPermission: 'Notifiche, così vedi se sta registrando',
    RecordingIssue.batteryOptimization:
        'Nessun limite di batteria, per continuare a schermo spento',
    RecordingIssue.backgroundLocation:
        'Posizione sempre, per continuare se il telefono chiude l’app',
    RecordingIssue.batterySaver:
        'Risparmio energetico disattivato, per continuare a schermo spento',
  };
  String get allow => 'Consenti';

  // how it works
  String get howTitle => 'Come funziona';
  List<(String, String)> get how => const [
    (
      'Che cosa viene registrato',
      'Da Avvia a Stop il telefono salva dove sei, circa una volta al secondo. Da qui l’app ricava discese, impianti e pause e li abbina alla mappa. Tutto resta su questo telefono finché non lo condividi o lo elimini. Se il backup di Android è attivo, porta le tue giornate sul prossimo telefono, ma non le foto né il gruppo.',
    ),
    (
      'Chi ti vede',
      'Nessuno, a meno che tu non ti unisca a un gruppo. Allora i suoi membri vedono la tua ultima posizione mentre registri. Il server non conserva la traccia della tua giornata e dimentica il gruppo quando termina. Puoi nasconderti in ogni momento.',
    ),
    (
      'Senza segnale',
      'Per registrare non serve internet. I tuoi amici appaiono dove erano l’ultima volta, e loro ti rivedono appena torna il segnale.',
    ),
    (
      'Orari d’arrivo',
      'I tempi vengono prima dalle tue salite in impianto, poi da quelle condivise dai gruppi, poi dai dati della mappa. Si condividono solo l’impianto e la sua durata, senza il tuo nome. Puoi disattivarlo.',
    ),
    (
      'Pendenza',
      'Viene dalle quote del terreno e dalla tua traccia. Non dice nulla sul pericolo di valanghe.',
    ),
  ];
  String get howServer => 'Un server tutto tuo';
  String get howServerText =>
      'L’app e il suo server sono open source. Il server è un piccolo programma. La pagina del progetto spiega come installarlo.';
  String get howServerOpen => 'Apri la pagina del progetto';
  String offlineOffer(String area) => 'Salvare la mappa di $area?';
  String offlineOfferText(int mb) => 'Funziona offline, circa $mb\u00A0MB';
  String get offlineKeep => 'Salva';
  String offlineLoading(String area) => 'Salvataggio della mappa di $area';
  String offlineFailed(String area) => 'Mappa di $area non salvata';
  String get offlineFailedText => 'Riprova con una connessione migliore.';
  String get offlineFullText => 'La memoria del telefono è piena. Libera prima un po’ di spazio.';
  String get offlineTitle => 'Mappa offline';
  String offlineKept(int mb, String date) => '$mb\u00A0MB, salvata il $date';
  String offlineKeepArea(String area, int mb) => 'Salva la mappa di $area, $mb\u00A0MB';
  String get offlineNowhere => 'Apri l’app in un comprensorio sciistico per salvarne la mappa.';
  String get offlineContents =>
      'Strade, località, boschi e acqua. Le ombre del rilievo richiedono una connessione.';
  String get refresh => 'Aggiorna';
  String get samsungTitle => 'Sui telefoni Samsung';
  String get samsungText =>
      'Se una giornata finisce comunque troppo presto: apri le impostazioni della batteria del telefono e aggiungi Ski Together alle app che non vanno mai in sospensione.';

  // piste map
  @override
  String get pisteMap => 'Cartina delle piste';
  @override
  String get normalMap => 'Mappa normale';
  @override
  String pisteMapOf(String name) => 'Cartina delle piste di $name';
  @override
  String pisteMapText(String host, int mb) =>
      'Arriva direttamente da $host, circa $mb\u00A0MB. Poi funziona anche offline.';
  @override
  String get pisteMapLoad => 'Scarica';
  @override
  String get pisteMapLoading => 'Download in corso';
  @override
  String get pisteMapPreparing => 'Preparazione della cartina';
  @override
  String get pisteMapMoved => 'Il sito del comprensorio non la offre più a questo indirizzo.';
  @override
  String get pisteMapPage => 'Apri la pagina del comprensorio';
  @override
  String get pisteMapUnreadable =>
      'Questo telefono non è riuscito ad aprire il file. La mappa normale funziona come prima.';
  @override
  String get pisteMapNew => 'Questa cartina è nuova. Non mostra ancora le posizioni.';
  @override
  String pisteMapMissing(String names) => 'Non su questa cartina: $names';
  @override
  String pisteMapCredits(String owner) =>
      'Cartina delle piste © $owner · posizioni © OpenStreetMap';
  @override
  String get pisteMapNotHere => 'Non sei su questa cartina.';
  @override
  String get pisteMapHold => 'Tieni premuto su un impianto o una pista.';
  @override
  String get pisteMapRough => 'È disegnata, non in scala: le posizioni sono solo approssimative.';

  // notifications
  String get noticeChannel => 'Registrazione';
  String get noticeChannelText => 'Appare mentre si registra una giornata di sci';
  String get noticePaused => 'Registrazione in pausa';
  String get noticeNoGps => 'Registrazione, in attesa del GPS';
  String get noticeNotRecording => 'Non viene registrato nulla';
  @override
  String get noticeBatterySaverText =>
      'A schermo spento non viene registrato nulla e gli amici non ti vedono. Tocca per disattivarlo.';
  @override
  String get noticeBatterySaverChannel => 'Risparmio energetico';
  String get noticeSaveFailed => 'Impossibile salvare: libera memoria';
  String get noticeStart => 'La tua giornata di sci viene salvata man mano';
  String noticeToTheTop(int minutes) => 'In cima tra ~$minutes min';
  String get noticeAlmostUp => 'Quasi in cima';
  String get noticeInterrupted => 'La registrazione è stata interrotta';
  String get noticeInterruptedText =>
      'Il telefono ha fermato l’app. Tocca qui per continuare la tua giornata.';
  String get noticeInterruptedChannel => 'Registrazione interrotta';
  String get noticeStillPaused => 'Ancora in pausa. Riprendere a registrare?';
  String get noticeStillPausedText => 'Sei di nuovo in movimento.';
  String get noticeStillPausedChannel => 'Registrazione ancora in pausa';
  String get noticeSaved => 'La tua giornata è salvata';
  String get noticeSavedText => 'La registrazione è terminata da sola.';
  String get noticeSavedChannel => 'Giornata salvata';
  String noticeMeet(String? by, String? place, {required bool moved}) => switch ((by, place)) {
    (null, null) => moved ? 'Il punto d’incontro è cambiato' : 'Nuovo punto d’incontro',
    (null, _) => moved ? 'Nuovo punto d’incontro: $place' : 'Punto d’incontro: $place',
    (_, null) =>
      moved ? '$by ha spostato il punto d’incontro' : '$by ha fissato un punto d’incontro',
    (_, _) => moved ? '$by, nuovo punto d’incontro: $place' : '$by, punto d’incontro: $place',
  };
  String noticeMeetTime(String time) => 'Circa $time per te';
  String get noticeMeetTap => 'Tocca qui per vederlo sulla mappa';
  String get noticeMeetChannel => 'Punto d’incontro';
  String get noticeMeetCancelled => 'Punto d’incontro annullato';

  String noticeMessage(String by, MessageKind kind) => switch (kind) {
    MessageKind.waiting => '$by ti aspetta',
    MessageKind.onBreak => '$by fa una pausa',
    MessageKind.goingOn => '$by riparte',
    MessageKind.comeToMe => '$by: vieni da me',
    MessageKind.onMyWay => '$by sta arrivando',
  };
  String get noticeMessageChannel => 'Messaggi dal gruppo';
  String noticeHelp(String by) => '$by ha bisogno di aiuto';
  String get noticeHelpChannel => 'Richieste di aiuto';
  String get noticeHelpNoPlace => 'Posizione ancora sconosciuta. Tocca per saperne di più.';
  String noticeHelpOver(String by) => 'La richiesta di aiuto di $by è finita';
  String get noticeHelpOverChannel => 'Fine di una richiesta di aiuto';
  String get noticeHelpLost => 'I tuoi amici non vedono più la tua richiesta di aiuto';
  String get noticeHelpLostText => 'Chiama il 112 se hai ancora bisogno di aiuto.';
  // While nothing is recorded, the one notification of my own call for help.
  String get noticeMyHelpNotSent => 'Richiesta di aiuto non ancora inviata';
  String get noticeMyHelpNotSentText =>
      'Se è urgente, chiama il 112. I tuoi amici lo sapranno appena avrai campo.';
  String noticeMyHelpSent(String time) => 'Richiesta di aiuto inviata alle $time';
  String get noticeMyHelpSentText => 'Tocca qui quando starai di nuovo bene.';
  String get noticeMyHelpOver => 'La tua richiesta di aiuto è finita';
  String get noticeMyHelpOverText => 'I tuoi amici lo sapranno appena avrai campo.';
  String get noticeMyHelpInterrupted => 'Richiesta di aiuto interrotta';
  String get noticeMyHelpInterruptedText =>
      'Il telefono ha fermato l’app. Tocca qui per riattivare la tua richiesta.';
  String get noticeMemberTap => 'Tocca per vedere dove';
  String get noticeSkiTimeStarted => 'Registrazione avviata';
  String noticeSkiTimeStartedText(String from, String to) =>
      'Impostata dalle $from alle $to. Tocca qui per vedere la tua giornata.';
  String get noticeSkiTimeStartedChannel => 'Registrazione avviata da sola';
  String get noticeSkiTimeTap => 'Tocca per registrare';
  String get noticeSkiTimeTapText => 'Il telefono non permette all’app di avviarsi da sola.';
  String get noticeSkiTimeTapChannel => 'Promemoria per registrare';

  // recording by itself
  String get skiTimes => 'Registrazione automatica';
  String get skiTimesOff => 'Disattivata';
  String get everyDay => 'Ogni giorno';
  String skiTimesFromTo(Set<int> days, String from, String to) =>
      '${skiDays(days)} dalle $from alle $to';
  String skiTimesText(Set<int> days, String from, String to) =>
      '${skiTimesFromTo(days, from, to)}, anche con l’app chiusa.';
  String get skiTimesDays => 'Giorni';
  String get skiTimesFrom => 'Dalle';
  String get skiTimesTo => 'Alle';
  String get skiTimesLastDay => 'Ultimo giorno';
  String get skiTimesMissing => 'L’app non può avviarsi da sola';
  String skiTimesMissingText(String from) =>
      'Finché non lo consenti, alle $from ricevi una notifica da toccare.';
  String get skiTimesMissingNoNotice => 'Finché non lo consenti, tocca tu Avvia.';
  String get goodToKnow => 'Buono a sapersi';
  List<String> skiTimesNotes(String to) => [
    'Dopo le $to la registrazione finisce quando per un’ora non hai sciato né preso un impianto.',
    'Pausa e Stop funzionano come sempre. Dopo Stop, quel giorno non riparte.',
    'I giorni senza impianti né discese non vengono salvati.',
    'Durante la registrazione il tuo gruppo vede dove sei.',
  ];
  String get skiTimesOffer => 'Domani avvio automatico?';
  String get skiTimesChoose => 'Scegli gli orari';
  String skiTimesToday(String from) => 'Parte da sola alle $from';
  String get skiTimesTodayText => 'Tocca Avvia se vuoi iniziare prima.';
  String get skipToday => 'Oggi no';
  String get skiTimesSkipped => 'Oggi non parte da sola';
  String get skiTimesSkippedText => 'Puoi comunque toccare Avvia.';
  String startAfterAll(String from) => 'Avvia comunque alle $from';
  String skiTimesTomorrow(String from) => 'Parte da sola domani alle $from';
  String skiTimesNext(int weekday, String from) =>
      'Parte da sola ${weekdayNames[weekday - 1]} alle $from';

  // quick messages and help
  String get messageTitle => 'Avvisa gli amici';
  Map<MessageKind, String> get messages => const {
    MessageKind.waiting: 'Ti aspetto',
    MessageKind.onBreak: 'Faccio una pausa',
    MessageKind.goingOn: 'Riparto',
    MessageKind.comeToMe: 'Vieni da me',
    MessageKind.onMyWay: 'Arrivo',
  };
  String get messageSent => 'Inviato ai tuoi amici';
  String get helpTitle => 'Chiedi aiuto';
  String call(String number) => 'Chiama il $number';
  String get helpPosition => 'La tua posizione da leggere al telefono';
  String get helpNoPosition => 'Ricerca della posizione…';
  String north(String degrees) => 'Nord $degrees°';
  String south(String degrees) => 'Sud $degrees°';
  String east(String degrees) => 'Est $degrees°';
  String west(String degrees) => 'Ovest $degrees°';
  String helpHeight(String height) => 'Quota $height';
  String helpAccuracy(String metres) => 'Precisione $metres';
  String helpPositionOld(String ago) => 'Eri qui $ago';
  String get helpFriends => 'I tuoi amici';
  String get helpHold => 'Tieni premuto per chiedere aiuto';
  String get helpFriendsText =>
      'Gli amici che stanno registrando o hanno l’app aperta vedono dove sei, se avete tutti campo. I soccorsi non vengono avvisati.';
  String get helpNotSent => 'Non ancora inviato';
  String get helpNotSentText =>
      'I tuoi amici non lo sanno ancora. Il telefono riprova finché non c’è campo. Se è urgente, chiama il 112.';
  String get helpNotSentKeepOpen =>
      'I tuoi amici non lo sanno ancora. Tieni l’app aperta e lo schermo acceso fino all’invio. Se è urgente, chiama il 112.';
  String helpSent(String time) => 'Inviato alle $time';
  String get helpNoAnswer => 'Ancora nessuna risposta. Se è urgente, chiama il 112.';
  String get helpNoPlaceSent =>
      'Il telefono non sa ancora dove sei. Tieni aperta questa pagina finché non lo sa.';
  String get helpNoPlaceYet =>
      'Il telefono non sa ancora dove sei. Appena lo saprà, lo vedranno anche i tuoi amici.';
  String get helpMoveKeepOpen =>
      'Se ti sposti, i tuoi amici lo vedono solo finché questa pagina è aperta.';
  String get helpLost => 'I tuoi amici non vedono più la tua richiesta';
  String get helpLostText =>
      'Non sei più nel gruppo, oppure è finito. Se hai ancora bisogno di aiuto, chiama il 112.';
  String get helpOver => 'Sto di nuovo bene';
  String friendNeedsHelp(String ago) => 'Ha bisogno di aiuto, chiesto $ago';
  String emergencyNumber(EmergencyNumber number) => switch (number) {
    EmergencyNumber.mountainRescue => 'Soccorso alpino in Austria',
    EmergencyNumber.europe => 'Numero di emergenza in tutta Europa',
  };
  String callFailed(String number) => 'L’app Telefono non si è aperta. Componi tu il $number.';
  String skiPatrol(String area) => 'Soccorso piste $area';
  String skiPatrolOwn(String area) => 'Soccorso piste $area, il tuo numero';
  String get patrolHours =>
      'Il soccorso piste c’è finché girano gli impianti. Altrimenti chiama il 112.';
  String patrolSource(String month) => 'Numero dal sito del comprensorio, controllato a $month.';
  String patrolOld(String ago) => 'È il soccorso piste del posto in cui eri $ago.';
  String get patrolAdd => 'Aggiungi il numero del soccorso piste';
  String get patrolOther => 'Sul cartello c’è un altro numero?';
  String get patrolChange => 'Cambia il tuo numero';
  String get patrolNumber => 'Numero';
  String get patrolHint => 'Come sul cartello';
  String get patrolNote =>
      'Con il prefisso del paese, ad esempio +43, funziona anche con una SIM di un altro paese. Resta su questo telefono, anche senza rete.';
  String get youCalledForHelp => 'Hai chiesto aiuto';
  String get helpWhere => 'Posizione';
  String get helpWhereUnknown => 'Il suo telefono non conosce la posizione. Prova a chiamare.';
  String get youAreOnYourWay => 'Hai detto che stai arrivando';
  String youSaid(String message) => 'Tu: $message';
  String get takeBack => 'Annulla';
}

class RouteTextsIt extends RouteTexts {
  const RouteTextsIt();

  // planning
  String get plan => 'Pianifica un percorso';
  String get tapGoal => 'Tocca dove vuoi andare';
  String get tapStart => 'Tocca da dove parti';
  String get tapNext => 'Tocca dove andare dopo';
  String get start => 'Partenza';
  String get savedRoutes => 'Percorsi salvati';
  String get nothingHere =>
      'Qui non c’è niente. Tocca un impianto, una pista o un rifugio, oppure tieni premuto su un altro posto.';
  String get full => 'Questo percorso è già abbastanza lungo.';
  String down(String lift) => '$lift in discesa';
  String about(String duration, String until) => 'circa $duration, fino\u00A0alle\u00A0$until';
  String hard(String distance, Difficulty hardest, {required bool ungroomed}) =>
      '$distance su ${S.pisteKind(hardest, ungroomed: ungroomed)}';

  // saving and sharing
  String get share => 'Condividi con il gruppo';
  String get shareTitle => 'Condividi il percorso';
  String get save => 'Salva';
  String get saveTitle => 'Salva il percorso';
  String get onlyMe => 'Solo per me';
  String get name => 'Nome';
  String get nameDefault => 'Il nostro percorso';
  String get setOff => 'Quando partite?';
  String get now => 'Adesso';
  String get otherTime => 'Altra ora';
  String tomorrow(String time) => 'Domani $time';
  String get groupEndsBefore => 'Il gruppo termina prima.';
  String get shared => 'Ora tutto il gruppo vede il percorso.';
  String get everybody => 'Tutti';
  String get onlyNear => 'Solo chi è vicino a te';
  String who(List<String> names) => names.length <= 3 ? S.listOf(names) : '${names.length} persone';
  String shareWith(String who) => 'Condividi con $who';
  String sharedWith(String who) => 'Condiviso con $who.';
  String get saved => 'Percorso salvato.';
  String get deleteTitle => 'Eliminare questo percorso?';
  String get deleteKeep => 'Tieni';

  // on the way
  String next(String name) => 'Prossimo: $name';
  String last(String name) => 'Ultimo: $name';
  String first(String name) => 'Partenza: $name';
  String until(String name, String time) => '$name, fino\u00A0alle\u00A0$time';
  String get done => 'Percorso completato';
  String get theEnd => 'Fine';
  String get loading => 'Cerco la strada';
  String get unknown => 'Non ancora sulla tua mappa';
  String get remove => 'Rimuovi percorso';
  String get removed => 'Percorso rimosso.';
  String get removeMine => 'Rimuovi dalla mia mappa';
  String get removedMine => 'Rimosso solo dalla tua mappa.';
  String get removeForAll => 'Rimuovi per tutti';
  String get everybodyHasIt => 'Ce l’ha tutto il gruppo.';
  String get showGroups => 'Mostra il percorso del gruppo';
  String get passed => 'Fatto';

  // the way to a hut, lift or piste
  String get here => 'Percorso fino a qui';
  String get addStop => 'Aggiungi una tappa';
  String get addHere => 'Aggiungi';
  String get changeStart => 'Cambia la partenza';
  String get replaced => 'Percorso sostituito.';
  String get added => 'Aggiunto al percorso.';
  String get changedMine => 'Modificato solo sulla tua mappa.';
  String get shareChanged => 'Condividi';
  String get endsThere => 'Il percorso finisce già lì.';
  String get savePlace => 'Salva questo posto';
  String get savePlaceTitle => 'Salva il posto';
  String get deletePlace => 'Elimina questo posto';
  String get placeDeleted => 'Posto eliminato.';

  // back to the others
  String get backToGroup => 'Torna al gruppo';
  String get backToRoute => 'Torna al percorso';
  String get catchThem => 'Raggiungili qui';
  String get goOnFrom => 'Continua da qui';
  String get theGroup => 'Il gruppo';
  String get noWayBack => 'Nessuna strada per tornare. La tua posizione è giusta?';
  String onPiste(String piste) => TextsIt._on(piste).replaceFirst('s', 'S');
  String pisteStart(String piste) => 'Inizio ${TextsIt._of(piste)}';
  String pisteEnd(String piste) => 'Fine ${TextsIt._of(piste)}';
  String get walk => 'A piedi';
  String onFoot(String distance) => '$distance a piedi';
}
