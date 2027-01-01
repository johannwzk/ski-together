// ignore_for_file: annotate_overrides
import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';
import '../route/route_strings.dart';
import '../strings.dart';

/// French. Short and informal ("tu"). The space before ":", "?" and "%" and inside
/// « » is a non-breaking one (U+00A0), so that no line starts with the sign.
class TextsFr extends Texts {
  const TextsFr();

  // changing a day
  String get notesTitle => 'Note et photos';
  String get noteTitle => 'Ta note';
  String get noteAdd => 'Écrire une note';
  String get noteEdit => 'Modifier la note';
  String get noteHint => 'Qu’est-ce qui a marqué ta journée ?';
  String get photosAdd => 'Ajouter des photos';
  String get photosFailed => 'Les photos n’ont pas pu être ajoutées. Réessaie.';
  String photo(int n, int all) => 'Photo $n sur $all';
  String get photoDelete => 'Supprimer la photo';
  String get photoDeleted => 'Photo supprimée';
  String get shareDay => 'Partager cette journée';
  String get sharePicture => 'Partager l’image';
  String get edit => 'Modifier';
  String get cutTitle => 'Raccourcir';
  String get cutText =>
      'Ce que tu coupes reste sur ce téléphone. Tu peux le récupérer ici à tout moment.';
  String get cutStart => 'Début';
  String get cutEnd => 'Fin';
  String get cutWhole => 'Tout l’enregistrement';
  String get minuteEarlier => 'une minute plus tôt';
  String get minuteLater => 'une minute plus tard';
  String get splitTitle => 'Diviser en deux';
  String get splitText => 'Tu obtiens deux journées, chacune avec ses chiffres.';
  String get splitAt => 'Début de la deuxième partie';
  String get splitSave => 'Diviser ici';
  String get joinTitle => 'Fusionner';
  String get joinText => 'Quel enregistrement de cette journée en fait partie ?';
  String get undo => 'Annuler';
  String get dayCut => 'Enregistré';
  String get daySplit => 'Ce sont maintenant deux journées';
  String get dayJoined => 'C’est maintenant une seule journée';
  String get dayDeleted => 'Journée supprimée';
  String get binTitle => 'Corbeille';
  String binText(int days) =>
      'Les journées supprimées restent ici $days jours. Ensuite, elles disparaissent pour de bon.';
  String keptUntil(String date) => 'Gardée jusqu’au $date';
  String get bringBack => 'Restaurer';
  String get dayBack => 'La journée est de retour';
  String get deleteForGood => 'Supprimer définitivement';
  String get deleteForGoodTitle => 'Supprimer définitivement cette journée ?';
  String get editFailed => 'Ça n’a pas marché. Rien n’a changé.';

  // backup
  String get backupTitle => 'Sauvegarde';
  String get backupNever => 'Pas encore de sauvegarde';
  String backupSaved(String date) => 'Dernière sauvegarde : $date';
  String get backupText =>
      'Toutes tes journées avec leurs photos, tes réglages et tes itinéraires dans un seul fichier. Garde-le où tu veux. La restauration n’efface jamais une journée.';
  String get backupSave => 'Sauvegarder';
  String get backupRestore => 'Restaurer';
  String get gpxSaveAll => 'Enregistrer toutes les journées en GPX';
  String get backupDone => 'Sauvegarde enregistrée.';
  String get gpxSaved => 'Journées enregistrées en GPX.';
  String get backupFailed => 'Ça n’a pas marché. Y a-t-il assez de place ?';
  String get backupTooNew =>
      'Cette sauvegarde vient d’une version plus récente. Mets d’abord l’appli à jour.';

  // tabs
  String get tabTogether => 'Ensemble';
  String get tabDay => 'Ma journée';
  String get tabHistory => 'Historique';

  // common
  String get cancel => 'Annuler';
  String get notNow => 'Pas maintenant';
  String get continueOn => 'Continuer';
  String get save => 'Enregistrer';
  String get close => 'Fermer';
  String get done => 'Terminé';
  String get next => 'Suivant';
  String get back => 'Retour';
  String get you => 'Toi';
  String get youObject => 'toi';
  String get tryAgain => 'Réessayer';
  String get settings => 'Réglages';
  String get lessThanAMinute => 'moins d’1 min';
  String get justNow => 'à l’instant';
  String ago(String span) => 'il y a $span';
  String daysAgo(int n) => 'il y a ${dayCount(n)}';
  List<String> get months => const [
    'janvier',
    'février',
    'mars',
    'avril',
    'mai',
    'juin',
    'juillet',
    'août',
    'septembre',
    'octobre',
    'novembre',
    'décembre',
  ];
  String monthTitle(int month) => const [
    'Janvier',
    'Février',
    'Mars',
    'Avril',
    'Mai',
    'Juin',
    'Juillet',
    'Août',
    'Septembre',
    'Octobre',
    'Novembre',
    'Décembre',
  ][month - 1];
  String date(DateTime day, {required bool withYear}) =>
      '${weekdays[day.weekday - 1]} ${day.day == 1 ? '1er' : day.day} ${months[day.month - 1]}${withYear ? ' ${day.year}' : ''}';
  String get decimalPoint => ',';
  String listOf(List<String> names) => names.length < 2
      ? names.join()
      : '${names.sublist(0, names.length - 1).join(', ')} et ${names.last}';
  String get tonight => 'cette nuit';
  String get tomorrowNight => 'demain soir';
  String weekdayNight(int weekday) => '${weekdayNames[weekday - 1]} soir';
  List<String> get weekdayNames => const [
    'lundi',
    'mardi',
    'mercredi',
    'jeudi',
    'vendredi',
    'samedi',
    'dimanche',
  ];
  List<String> get weekdays => const ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];

  /// "jusqu’à samedi soir", but "jusqu’au sam. 16 janvier".
  static String _until(String night) =>
      night.contains(RegExp(r'\d')) ? 'jusqu’au $night' : 'jusqu’à $night';
  static String _capital(String text) => text[0].toUpperCase() + text.substring(1);

  // recording
  String get start => 'Démarrer';
  String get resume => 'Reprendre';
  String get pause => 'Pause';
  String get stop => 'Arrêter';
  String get stopTitle => 'Terminer cette journée ?';
  String get stopText =>
      'Elle est enregistrée dans l’historique. Tu peux redémarrer à tout moment.';
  String get stopConfirm => 'Terminer et enregistrer';
  String get stopKeep => 'Continuer l’enregistrement';
  String get recording => 'Enregistrement';
  String get paused => 'En pause';
  String pausedSince(String time) => 'En pause depuis $time';
  String get pausedText => 'Rien n’est enregistré.';
  String get saveFailed => 'Impossible d’enregistrer ta journée';
  String get saveFailedText =>
      'La mémoire du téléphone est sans doute pleine. Supprime quelque chose, l’appli continue d’essayer.';
  String get noGps => 'En attente du GPS';
  String recordingSince(String time) => 'Enregistrement depuis $time';

  // problems with recording
  String get fix => 'Corriger';
  String get later => 'Plus tard';
  Map<RecordingIssue, String> get issueTitles => const {
    RecordingIssue.locationPermission: 'La position n’est pas autorisée',
    RecordingIssue.preciseLocation: 'Position approximative seulement',
    RecordingIssue.locationServiceOff: 'La localisation est désactivée',
    RecordingIssue.notificationPermission: 'Les notifications sont désactivées',
    RecordingIssue.batteryOptimization: 'L’économie de batterie peut arrêter l’enregistrement',
    RecordingIssue.backgroundLocation: 'La position n’est pas autorisée en permanence',
    RecordingIssue.batterySaver: 'L’économie d’énergie est activée',
  };
  String get notAllAllowed => 'Tout n’est pas encore autorisé';
  Map<RecordingIssue, String> get issueTexts => const {
    RecordingIssue.locationPermission: 'Sans ta position, rien ne peut être enregistré.',
    RecordingIssue.preciseLocation: 'Impossible d’enregistrer ta journée comme ça. La position est fausse d’un kilomètre ou plus.',
    RecordingIssue.locationServiceOff:
        'Rien n’est enregistré tant que la localisation est désactivée.',
    RecordingIssue.notificationPermission:
        'Tu ne vois ni si l’enregistrement tourne, ni les nouveaux points de rendez-vous.',
    RecordingIssue.batteryOptimization:
        'Quand l’écran est éteint, une partie de ta journée peut manquer.',
    RecordingIssue.backgroundLocation:
        'Si ton téléphone ferme l’appli, l’enregistrement ne reprend pas tout seul.',
    RecordingIssue.batterySaver: 'Avec l’économie d’énergie et l’écran éteint, rien n’est enregistré et tes amis ne te voient pas.',
  };

  // live numbers
  String get speed => 'Vitesse';
  String get maxSpeed => 'Vitesse max';
  String get avgSpeed => 'Moyenne';
  String get now => 'Actuelle';
  String get steepness => 'Pente';
  String get steepest => 'Pente max';
  String get average => 'Moyenne';
  String get altitude => 'Altitude';
  String get highest => 'Au plus haut';
  String get lowest => 'Au plus bas';
  String get skiDistance => 'À ski';
  String get liftDistance => 'En remontée';
  String get totalDistance => 'Total';
  String get descentLabel => 'Dénivelé';
  String downBy(String height) => '$height de descente';
  String upBy(String height) => '$height de montée';
  String get ascent => 'Montée';
  String get vertical => 'Dénivelé';
  String get length => 'Longueur';
  String get time => 'Durée';
  String get skiing => 'À ski';
  String get lifts => 'Remontées';
  String get rest => 'Pause';
  String get skiDay => 'Journée de ski';
  String get runs => 'Descentes';
  String get topIn => 'En haut dans';

  // my day
  String get dayIdleTitle => 'Quand tu veux';
  String get dayIdleText =>
      'Touche Démarrer à la première remontée. Descentes, remontées et pauses sont reconnues toutes seules, même hors-piste.';
  String get dayTimeline => 'Ta journée';
  String get dayEmpty => 'Ta première remontée ou descente apparaîtra ici.';
  String get showDay => 'Voir cette journée';
  String get breaks => 'Pauses';
  String get earlier => 'Plus tôt';
  String get laterOn => 'Plus tard';
  String get segmentRun => 'Descente';
  String get segmentLift => 'Remontée';
  String get segmentRest => 'Pause';
  String get segmentWait => 'Pause / attente';
  String get offPiste => 'Hors-piste';

  // history
  String get historyEmptyTitle => 'Aucune journée';
  String get historyEmptyText =>
      'Tes journées enregistrées sont gardées ici, sur ce téléphone. Tu viens d’une autre appli ou d’un autre téléphone ? Enregistre là-bas tes journées en GPX ou dans une sauvegarde, puis importe-les ici.';
  String get importDays => 'Importer des journées';
  String season(int startYear) => 'Saison $startYear/${(startYear + 1) % 100}';
  String get allSeasons => 'Toutes';
  String get bests => 'Records';
  String get bestDay => 'Dénivelé max';
  String get fastestRun => 'Descente la plus rapide';
  String get longestRun => 'Descente la plus longue';
  String get steepestRun => 'Descente la plus raide';
  String get days => 'Jours';
  String dayCount(int n) => n == 1 ? '1 jour' : '$n jours';
  String runCount(int n) => n < 2 ? '$n descente' : '$n descentes';
  String liftCount(int n) => n < 2 ? '$n remontée' : '$n remontées';
  String get imported => 'Importé';
  String get undoImport => 'Annuler';
  String get importReading => 'Lecture de tes journées';
  String importProgress(int done, int total) => '$done fichiers sur $total';
  String importDone(ImportResult r) {
    final fresh = r.imported + r.extended > 0;
    final known = r.duplicates;
    if (!fresh && known == 0) return 'Aucune journée de ski dans ces fichiers.';
    if (!fresh) {
      return known == 1 ? 'Cette journée était déjà là.' : 'Les $known journées étaient déjà là.';
    }
    return '${[if (r.imported > 0) '${dayCount(r.imported)} en plus', if (r.extended > 0) '${dayCount(r.extended)} en plus long', if (known > 0) '$known déjà là'].join(', ')}.';
  }

  String importUnreadable(List<String> files) {
    final more = files.length - 3;
    return 'Illisible : ${files.take(3).join(', ')}${more > 0 ? ' et $more de plus' : ''}';
  }

  String get importFailed =>
      'Impossible de lire ces fichiers. Choisis des fichiers GPX ou un zip qui en contient.';
  String get avgSkiSpeed => 'Vitesse moyenne à ski';
  String get liftDistanceLong => 'Distance en remontée';
  String get totalDistanceLong => 'Distance totale';
  String get highestPoint => 'Point le plus haut';
  String get lowestPoint => 'Point le plus bas';
  String get steepestPart => 'Passage le plus raide';
  String get avgSlope => 'Pente moyenne à ski';
  String over(String length) => 'Sur $length';
  String get rename => 'Renommer';
  String get renameTitle => 'Nom de cette journée';
  String get share => 'Partager en GPX';
  String get shareFailed => 'Le partage n’a pas marché. Réessaie.';
  String get delete => 'Supprimer';
  String get sessionMissing => 'Impossible d’ouvrir cette journée.';
  String get more => 'Plus';
  String get colorBySpeed => 'Vitesse';
  String get colorBySteepness => 'Pente';
  String get chartTitle => 'Au fil de la journée';
  String get chartAltitude => 'Altitude';
  String get chartSpeed => 'Vitesse';
  String get chartByDistance => 'Distance';
  String get chartByTime => 'Durée';
  String get fastRide => 'Passage le plus rapide';
  String get fastRideText =>
      'À partir de 100 m, c’est la vitesse moyenne. Touche une ligne pour la voir sur la carte.';
  String get wholeDay => 'Toute la journée';
  String get numbers => 'Chiffres';
  String get recordTime => 'Durée totale';
  String get showOnMap => 'Voir sur la carte';

  // a day in detail
  String get runsAndLifts => 'Descentes et remontées';
  String get momentSlider => 'Moment sur la carte';
  String get largerMap => 'Agrandir la carte';
  String get smallerMap => 'Réduire la carte';
  String get replayStart => 'Lire';
  String get replayPause => 'Pause';
  String get replaySpeed => 'Vitesse de lecture';
  String get runParts => 'Pistes de cette descente';
  String partSteepness(String average, String steepest) => 'Pente $average, max $steepest';
  String upTo(String speed) => 'max $speed';
  String onAverage(String speed) => 'moyenne $speed';

  // map
  String get locateMe => 'Aller à ma position';
  String get search => 'Chercher sur la carte';
  String get searchHint => 'Remontée, piste, refuge';
  String get searchClear => 'Effacer';
  String get searchNothing => 'Rien de ce nom sur ta carte.';
  Map<FindKind, String> get findKinds => const {
    FindKind.hut: 'Refuges',
    FindKind.toilets: 'Toilettes',
    FindKind.lift: 'Remontées',
    FindKind.piste: 'Pistes',
    FindKind.own: 'Mon endroit',
  };
  String get fitAll => 'Voir tout le monde';
  String get layers => 'Affichage de la carte';
  String get colorPistes => 'Colorer les pistes selon';
  String get byDifficulty => 'Difficulté';
  String get bySteepness => 'Pente';
  String get fadeHarder => 'Estomper les pistes trop dures pour moi';
  String get showSkiRoutes => 'Itinéraires à ski';
  String get steepnessNote => 'Pente de la piste, pas le risque d’avalanche.';
  String get steepnessColorsTitle => 'Couleurs de la pente';
  Map<SteepnessColors, String> get steepnessColors => const {
    SteepnessColors.greenToRed: 'Du vert au rouge',
    SteepnessColors.blueToRed: 'Du bleu au rouge, aussi pour les daltoniens',
    SteepnessColors.yellowToViolet: 'Du jaune au violet',
    SteepnessColors.blues: 'Nuances de bleu',
    SteepnessColors.grayToRed: 'Seul ce qui est raide en rouge',
  };
  String get noPosition => 'Ta position n’est pas encore connue. Va dehors ou attends un instant.';
  String get mapOffline => 'Pas de connexion. Carte des pistes de la dernière fois.';
  String get mapMissing => 'Pas de connexion. Remontées et pistes manquent encore.';
  String get mapLoading => 'Chargement des remontées et des pistes';

  // friends
  String get pausedSharing => 'Position masquée';
  String sittingOut(String since) => 'Ne skie plus depuis $since';
  String get noPositionYet => 'Pas encore de position';
  // A lift without a name is called by its type: "Télésiège".
  String onLift(String name) => liftTypes.containsValue(name) ? onALift : 'Remontée $name';
  String get onALift => 'Dans une remontée';
  String skiingOn(String name) => 'Skie sur ${_piste(name)}';

  /// 'la piste 11'; a name stays as it is.
  static String _piste(String name) => switch (name) {
    _ when name.startsWith('Piste ') => 'la piste ${name.substring(6)}',
    _ when name.startsWith('Pistes ') => 'les pistes ${name.substring(7)}',
    _ => name,
  };

  /// "de la piste 11", "de Traverse", "d’Arlen".
  static String _of(String name) => switch (_piste(name)) {
    final n when n.startsWith('les pistes ') => 'des ${n.substring(4)}',
    final n when n.startsWith(RegExp('[aeiouàâéèêîôœ]', caseSensitive: false)) => 'd’$n',
    final n => 'de $n',
  };
  String get skiingOff => 'Skie hors-piste';
  String get takingBreak => 'En pause';
  String takingBreakSince(String min) => 'En pause depuis $min';
  String seen(String ago) => 'Dernière position $ago';
  String at(String name, String time) => '$name à $time';
  String since(String name, String time) => '$name depuis $time';
  String get distance => 'Distance';
  String get lastPlace => 'Dernier endroit connu';
  String ifTheyStayOn(String piste) => 'En restant sur ${_piste(piste)}';
  String get ifTheyGoOn => 'En repartant bientôt';
  String get ifTheyTurnOff => 'En tournant avant';
  String get meetThere => 'Se retrouver là';
  String get toTheTop => 'jusqu’en haut';
  String get toTheBottom => 'jusqu’en bas';
  String probablyAt(String place) => 'Sans doute ici : $place';
  String standingOnLift(String name) => '${onLift(name)}, à l’arrêt';
  String stoppedOn(String piste) => 'À l’arrêt sur ${_piste(piste)}';
  String estimatedSince(String ago) => 'Dernière position $ago, estimation';
  String lastSeen(String ago) => 'Dernière position $ago';
  String lastSeenOn(String ago, String on) => 'Dernière position $ago : $on';
  String lastSeenBattery(String ago, int percent) =>
      'Dernière position $ago, batterie à $percent\u00A0%';
  @override
  String lastSeenBatterySaver(String ago) => 'Dernière position $ago, économie d’énergie activée';
  @override
  String get silentGuess => 'Peut-être pas de réseau, ou l’économie d’énergie est activée.';
  String get possibleAccident => 'Accident possible';
  String get possibleAccidentText =>
      'Son téléphone a senti un choc violent en skiant et n’a pas bougé depuis. Appelle peut-être.';
  String away(String distance) => 'à $distance';
  String lowBattery(int percent) => 'Batterie $percent\u00A0%';
  String get youNotSharing => 'Touche Démarrer pour que tes amis te voient';
  String get youNotSharingPaused => 'En pause. Tes amis voient ton dernier arrêt.';
  String get showMe => 'Me montrer';
  String headCount(int n) => n == 1 ? 'Toi seulement' : '$n personnes';
  String get youPaused => 'Personne ne voit où tu es.';
  String get youSitOut => 'Tu fais une pause. Les autres prévoient sans toi.';
  String get joinInAgain => 'Revenir';
  String get alone => 'Personne d’autre pour l’instant. Invite tes amis.';
  String offline(String ago) => 'Pas de connexion. Dernière mise à jour $ago.';
  String get connecting => 'Connexion';

  // meeting
  String get whereToMeet => 'Où se retrouver ?';
  String get meetHere => 'Se retrouver ici';
  @override
  String get whoIsHere => 'À cet endroit';
  String get meetTitle => 'Bons points de rendez-vous';
  String get meetNote =>
      'Les durées sont des estimations, selon les pistes que chaque personne skie.';
  String meetShortWay(int people) => 'Tout près pour $people d’entre vous';
  String get meetSearching => 'Recherche d’endroits accessibles à tout le monde';
  String liftTop(String lift) => 'Arrivée $lift';
  String liftBottom(String lift) => 'Départ $lift';
  String pisteBottom(String piste) => 'Bas ${_of(piste)}';
  String pistesMeet(String one, String other) => 'Où ${_piste(one)} rejoint ${_piste(other)}';
  String get meetHereTitle => 'Se retrouver ici ?';
  String meetWithout(List<String> names) => 'Sans ${listOf(names)} : pas de position récente.';
  @override
  String myPlaceOld(String ago) => 'Ta position date d’$ago.';
  String get meetWho => 'Qui vient ?';
  String get meetTooFew => 'Choisis au moins deux personnes.';
  String meetHardPiste(
    String name,
    String distance,
    Difficulty hardest, {
    required bool ungroomed,
  }) => '$name doit skier $distance sur ${pisteKind(hardest, ungroomed: ungroomed)}.';
  String meetHardPisteYou(String distance, Difficulty hardest, {required bool ungroomed}) =>
      'Tu dois skier $distance sur ${pisteKind(hardest, ungroomed: ungroomed)}.';
  String meetNeedsLift(String name) =>
      '$name a besoin d’une remontée qui est peut-être déjà fermée.';
  String get meetNeedsLiftYou => 'Tu as besoin d’une remontée qui est peut-être déjà fermée.';
  String get meetNeedLift => 'Certains ont besoin d’une remontée qui est peut-être déjà fermée.';
  String get meetTimes => 'Temps pour y aller';
  String get meetMoved => 'Point de rendez-vous fixé.';
  String meetReplaceTitle(String old) => 'Remplacer « $old » ?';
  String meetReplaceText(String place) => 'Le point de rendez-vous sera alors « $place ».';
  String get meetReplace => 'Remplacer';
  String get meetKeep => 'Garder';
  String youSki(Difficulty hardest) =>
      'Tu vas jusqu’aux pistes ${difficultyColors[hardest]!.toLowerCase()}s';
  String get change => 'Modifier';
  String get meetNone =>
      'Aucun endroit accessible à tout le monde. Appuie longuement sur la carte pour en choisir un toi-même.';
  String get meetAnywhere => 'Partout';
  String get meetRestaurants => 'Restaurants';
  String get meetNoRestaurant => 'Aucun restaurant accessible sur la carte.';
  String get meetPoint => 'Point de rendez-vous';
  String meetBy(String name) => 'Fixé par $name';
  String get meetByYou => 'Fixé par toi';
  String get meetClear => 'Retirer';
  String get meetOwnName => 'Nom de l’endroit';
  String meetWait(String time) => 'Attente la plus longue : $time';
  Map<PlaceKind, String> get placeKinds => const {
    PlaceKind.hut: 'Refuge',
    PlaceKind.restaurant: 'Restaurant',
    PlaceKind.cafe: 'Café',
    PlaceKind.bar: 'Bar',
    PlaceKind.toilets: 'Toilettes',
  };
  String placeAway(String time) => 'à $time d’ici';
  String get placeHere => 'Tu y es';
  String noWay(OutOfReach why) => switch (why) {
    OutOfReach.startOffMap => 'Tu es trop loin des remontées et des pistes de ta carte',
    OutOfReach.goalOffMap => 'Cet endroit est trop loin des remontées et des pistes de ta carte',
    OutOfReach.notConnected => 'Aucune remontée ni piste n’y mène d’ici',
  };
  String get alreadyThere => 'Sur place';
  String get noRoute => 'Aucun chemin';

  // groups
  String get noGroupTitle => 'Skier entre amis';
  String get noGroupText => 'Retrouvez-vous sur la carte.';
  String lostGroupTitle(String name) => 'Tu n’es plus dans « $name »';
  String groupOverTitle(String name) => '« $name » est terminé';
  String get groupOverText => 'Plus personne ne te voit.';
  String get lostGroupText =>
      'Le groupe est terminé, ou un admin t’en a fait sortir. Plus personne ne t’y voit.';
  String get createGroup => 'Créer un groupe';
  String get joinGroup => 'Rejoindre un groupe';
  String get invite => 'Inviter';
  String get inviteTitle => 'Inviter des amis';
  String get inviteText => 'Envoie le lien, ou fais scanner le code.';
  String get inviteShare => 'Envoyer l’invitation';
  String inviteMessage(String link) => 'Viens skier avec moi aujourd’hui : $link';
  String get inviteCopy => 'Copier le lien';
  String get copied => 'Lien copié.';
  String get groupName => 'Nom du groupe';
  String groupOf(String name) => 'Groupe ${_of(name)}';
  String get otherServer => 'Utiliser un autre serveur';
  String get server => 'Serveur';
  String get serverHelp => 'Ton propre serveur, ou celui d’amis.';
  String get serverInvalid => 'Saisis une adresse comme ski.example.org.';
  String serverFound(String name) => 'Connecté à $name';
  String get createCode => 'Code pour les nouveaux groupes';
  String get createCodeHelp =>
      'Ce serveur demande un code. La personne qui le gère peut te le donner.';
  String get duration => 'Combien de temps';
  String get durationToday => 'Aujourd’hui';
  String get durationTomorrow => 'Demain';
  String durationDays(int n) => dayCount(n);
  String groupLasts(String night) =>
      '${_capital(_until(night))}. Ensuite, le groupe se termine tout seul.';
  String get joinScan => 'Scanner le code QR';
  String get joinOr => 'ou';
  String get joinPaste => 'Coller le lien d’invitation';
  String get joinInvalid => 'Ce n’est pas un lien d’invitation. Redemande le lien ou le code QR.';
  String get scanText => 'Vise le code QR sur l’autre téléphone.';
  String get scanDenied =>
      'L’appareil photo n’est pas autorisé. Autorise-le dans les réglages du téléphone, ou colle le lien.';
  String joinNamed(String group) => 'Rejoindre « $group » ?';
  String get joinConfirmTitle => 'Rejoindre ce groupe ?';
  String get inviteOver => 'Cette invitation n’est plus valable';
  String get inviteOverText => 'Demande une nouvelle invitation à tes amis.';
  String joinConfirmText(int members, String night) =>
      '${members == 1 ? '1 personne' : '$members personnes'}, ${_until(night)}';
  String get joinConfirmNote => 'Le groupe voit où tu es pendant que tu enregistres.';
  String joinLeavesOld(String name) => 'Tu quittes « $name ».';
  String get join => 'Rejoindre';
  String get leaveGroup => 'Quitter le groupe';
  String get leaveTitle => 'Quitter ce groupe ?';
  String get leaveText => 'Ta position est effacée du serveur. L’enregistrement continue.';
  String get leave => 'Quitter';
  String get sitOut => 'Ne pas skier un moment';
  String get sitOutText => 'Les rendez-vous sont prévus sans toi. Tu restes sur la carte.';
  String get hideMe => 'Masquer ma position';
  String get hideMeText => 'Personne ne voit où tu es. L’enregistrement continue.';
  String get admin => 'Admin';
  String get follower => 'Suit dans le navigateur';
  String get leaveOut => 'Ne pas compter pour l’instant';
  String get leaveOutText =>
      'Les rendez-vous sont prévus sans cette personne. Elle reste sur la carte.';
  String get countIn => 'Compter à nouveau';
  String get countInText => 'Les rendez-vous sont à nouveau prévus avec cette personne.';
  String get makeAdmin => 'Nommer admin';
  String get dropAdmin => 'Ne plus être admin';
  String get removeMember => 'Retirer du groupe';
  String removeTitle(String name) => 'Retirer $name du groupe ?';
  String get removeText =>
      'Cette personne ne verra plus personne ici. Le lien d’invitation change, l’ancien ne marche plus.';
  String get remove => 'Retirer';
  String get memberGone => 'N’est plus dans le groupe';
  String get editGroup => 'Modifier le groupe';
  String get lastsUntil => 'Durée du groupe';
  String get dayEarlier => 'Un jour de moins';
  String get dayLater => 'Un jour de plus';
  String get endGroup => 'Terminer pour tout le monde';
  String endTitle(String name) => 'Terminer « $name » pour tout le monde ?';
  String get endText =>
      'Plus personne ne verra les autres. Chacun garde ses propres enregistrements.';
  String groupEnds(String night) => _capital(_until(night));
  String groupError(String code) => switch (code) {
    'offline' => 'Pas de connexion. Vérifie ton réseau et réessaie.',
    'not_a_server' => 'Pas de serveur de groupes à cette adresse. Vérifie l’orthographe.',
    'incompatible' => 'Ce serveur utilise une autre version. Mets à jour l’appli ou le serveur.',
    'wrong_create_code' => 'Le code est faux. Demande à la personne qui gère le serveur.',
    'not_found' => 'Ce groupe n’existe plus. Demande une nouvelle invitation.',
    'group_full' => 'Ce groupe est complet.',
    'too_many_requests' => 'Trop d’essais. Attends une minute et réessaie.',
    'member_gone' => 'Cette personne a déjà quitté le groupe.',
    'not_admin' => 'Seul un admin du groupe peut faire ça.',
    'unauthorized' => 'Tu n’es plus dans ce groupe. Rejoins-le avec une invitation.',
    'bad_request' => 'Le serveur n’a pas accepté. Vérifie ce que tu as saisi.',
    _ => 'Le serveur a un problème. Réessaie dans un instant.',
  };

  // lifts and pistes
  Map<LiftType, String> get liftTypes => const {
    LiftType.chairLift: 'Télésiège',
    LiftType.gondola: 'Télécabine',
    LiftType.cableCar: 'Téléphérique',
    LiftType.mixedLift: 'Télémix',
    LiftType.funicular: 'Funiculaire',
    LiftType.railway: 'Train',
    LiftType.dragLift: 'Téléski',
    LiftType.tBar: 'Téléski à archets',
    LiftType.jBar: 'Téléski à archets',
    LiftType.platter: 'Téléski à perches',
    LiftType.ropeTow: 'Fil neige',
    LiftType.magicCarpet: 'Tapis roulant',
    LiftType.other: 'Remontée',
  };
  String get rideTime => 'Durée du trajet';
  String estimateSource(LiftEstimate e) => switch (e.source) {
    LiftEstimateSource.mine =>
      e.samples == 1 ? 'd’après ton trajet' : 'd’après tes ${e.samples} trajets',
    LiftEstimateSource.group => 'd’après ${e.samples} trajets de groupes',
    LiftEstimateSource.mapData => 'd’après la carte',
    LiftEstimateSource.guess => 'estimée selon le type de remontée',
  };
  String rideTimeSource(LiftEstimate e) => 'Durée du trajet ${estimateSource(e)}';
  String get heightProfile => 'Profil';
  String seats(int n) => '$n places';
  String persons(int n) => '$n personnes';
  Map<Difficulty, String> get difficulties => const {
    Difficulty.novice: 'Débutant',
    Difficulty.easy: 'Facile',
    Difficulty.intermediate: 'Moyenne',
    Difficulty.advanced: 'Difficile',
    Difficulty.expert: 'Très difficile',
    Difficulty.extreme: 'Extrême',
    Difficulty.freeride: 'Itinéraire à ski',
    Difficulty.unknown: 'Non classée',
  };
  // Of "la piste".
  Map<Difficulty, String> get difficultyColors => const {
    Difficulty.novice: 'Verte',
    Difficulty.easy: 'Bleue',
    Difficulty.intermediate: 'Rouge',
    Difficulty.advanced: 'Noire',
  };

  /// After "sur".
  @override
  String get simpleMode => 'Mode simple';
  @override
  String get simpleModeText => 'Le mode simple ne montre que la vitesse max et la distance.';
  @override
  String get showEverything => 'Tout';
  @override
  String get whatIsShown => 'Ce qui est affiché';
  @override
  String get chooseShown => 'Choisir l’affichage';
  @override
  String get shownOffer => 'Trop de chiffres ? Choisir l’affichage';
  @override
  String get shownHint => 'Garde le doigt sur un élément pour le masquer';
  @override
  String get shownKept => 'Ou choisis ici. Tout reste enregistré.';
  @override
  String hidePart(String part) => 'Masquer « $part »';
  @override
  String partHidden(String part) =>
      '« $part » est masqué. Tu peux le réafficher dans les réglages.';
  @override
  String get shownDescent => 'Dénivelé, descentes et remontées';
  @override
  String get shownOnMap => 'Chiffres au-dessus de la carte';
  @override
  String get slopeInPercent => 'Pente en pour cent';
  @override
  String get slopeInPercentText => '45° font 100 %';
  @override
  String pisteKind(Difficulty d, {required bool ungroomed}) => switch (d) {
    Difficulty.novice => 'piste verte',
    Difficulty.easy => 'piste bleue',
    Difficulty.intermediate => 'piste rouge',
    Difficulty.advanced => 'piste noire',
    Difficulty.expert => 'piste très difficile',
    Difficulty.extreme => 'piste extrême',
    Difficulty.freeride when ungroomed => 'un itinéraire à ski non damé',
    Difficulty.freeride => 'un itinéraire à ski qui n’est peut-être pas damé',
    Difficulty.unknown => 'piste non classée',
  };

  String pisteNumbers(List<String> refs) => 'Pistes ${refs.join(', ')}';
  String pisteNumber(String ref) => 'Piste $ref';
  String get unnamedPiste => 'Piste sans nom';
  String junction(String pistes) => pistes.isEmpty ? 'Jonction' : 'Jonction $pistes';
  String get spot => 'Endroit sur la carte';
  String get steepnessAlong => 'Pente de haut en bas';
  String get noProfile => 'Pas de données d’altitude ici.';

  // settings
  String get yourName => 'Ton nom';
  String get nameMissing => 'Saisis ton nom, pour que tes amis te reconnaissent.';
  String get yourColor => 'Ta couleur';
  String colorNumber(int n) => 'Couleur $n';
  String get hardestPiste => 'La piste la plus dure que tu skies';
  String get hardestPisteText =>
      'Les itinéraires et les rendez-vous ne passent par des pistes plus dures que s’il n’y a pas d’autre chemin.';
  String get askHardest => 'Quelles pistes aimes-\u2060tu ?';
  String get askHardestText =>
      'Pour les itinéraires et les points de rendez-vous. Tu peux changer plus tard.';
  String upToPiste(Difficulty hardest) => 'Jusqu’aux ${difficultyColors[hardest]!.toLowerCase()}s';
  String get appearance => 'Apparence';
  Map<ThemeChoice, String> get themes => const {
    ThemeChoice.system: 'Téléphone',
    ThemeChoice.light: 'Clair',
    ThemeChoice.dark: 'Sombre',
  };
  String get language => 'Langue';
  String get languageOfPhone => 'Comme sur le téléphone';
  String get units => 'Unités';
  String get shareLiftTimes => 'Partager les durées des remontées';
  String get shareLiftTimesText =>
      'Envoie « remontée, 7:40 min » au serveur de ton groupe, sans nom ni date. Les heures d’arrivée sont meilleures pour tout le monde.';
  String get joinShortBreaks => 'Les courtes pauses comptent comme du ski';
  String get joinShortBreaksText =>
      'Les pauses de 5 minutes au plus font partie de la descente qui précède. Longueurs et vitesses ne changent pas.';
  String get keepScreenOn => 'Garder l’écran allumé';
  String get keepScreenOnText => 'Pendant l’enregistrement. Consomme nettement plus de batterie.';
  String get reliability => 'Enregistrement fiable';
  String get reliabilityOk => 'Tout est réglé.';
  String get about => 'À propos, licences et données';
  String version(String v) => 'Version $v';
  String get demoOn =>
      'Journée de démo activée. Appuie encore longuement sur la version pour l’arrêter.';
  String get demoOff => 'Journée de démo terminée.';

  // about
  String get aboutTitle => 'À propos';
  String get aboutText =>
      'Ski Together est gratuit, open source et sans publicité. Tes journées restent sur ce téléphone et dans sa propre sauvegarde. Seul un groupe que tu rejoins voit où tu es, et son serveur ne garde aucune trace de ta journée.';
  String get aboutData => 'Données de la carte';
  String get aboutLicenses => 'Licences open source';
  List<(String, String, String)> get dataSources => const [
    (
      'Contributeurs d’OpenStreetMap',
      'Remontées, pistes et carte, ODbL',
      'https://www.openstreetmap.org/copyright',
    ),
    ('OpenSkiMap', 'Données de ski préparées, ODbL', 'https://openskimap.org'),
    ('OpenFreeMap et OpenMapTiles', 'Fond de carte', 'https://openfreemap.org'),
    (
      'Terrain Tiles',
      'Altitudes de Mapzen, SRTM, EU-DEM et d’autres',
      'https://github.com/tilezen/joerd/blob/master/docs/attribution.md',
    ),
    (
      'Mapterhorn',
      'Altitudes du terrain pour la pente, données ouvertes de nombreux pays',
      'https://mapterhorn.com/attribution',
    ),
  ];
  String get linkFailed => 'Impossible d’ouvrir la page.';

  // first start
  String get welcome => 'Tu skies en solo ou à plusieurs ?';
  String get solo => 'Juste moi';
  String get soloText => 'Enregistrer mes descentes et remontées';
  String get withFriends => 'Avec des amis';
  String get withFriendsText => 'Se voir sur la carte';
  String get friendsName => 'Comment t’appellent tes amis ?';

  // asked when Start is pressed
  Map<RecordingIssue, String> get askTitles => const {
    RecordingIssue.locationPermission: 'Ta position dessine ta trace',
    RecordingIssue.preciseLocation: 'Il faut ta position exacte',
    RecordingIssue.locationServiceOff: 'La localisation est désactivée',
  };
  Map<RecordingIssue, String> get askTexts => const {
    RecordingIssue.locationPermission: 'Toi seul la vois, et un groupe si tu en rejoins un.',
    RecordingIssue.preciseLocation: 'L’approximative est fausse d’un kilomètre ou plus, ta journée ne peut pas être enregistrée.',
    RecordingIssue.locationServiceOff: 'Active-la sur ce téléphone pour enregistrer.',
  };
  String get keepTitle => 'Enregistrer même quand l’écran est éteint';
  String get keepText =>
      'Les téléphones aiment arrêter les applis dans la poche. Autorise ceci pour que ta journée soit complète.';
  String get prepareTitle => 'Prépare-toi pour les pistes';
  String get prepareText => 'Fais-le maintenant, et garde tes gants à la remontée.';
  Map<RecordingIssue, String> get prepareSteps => const {
    RecordingIssue.locationPermission:
        'La position, pour dessiner ta trace et reconnaître remontées et descentes',
    RecordingIssue.preciseLocation: 'La position exacte, pour distinguer les remontées des pistes',
    RecordingIssue.locationServiceOff: 'La localisation activée',
    RecordingIssue.notificationPermission:
        'Les notifications, pour voir si l’enregistrement tourne',
    RecordingIssue.batteryOptimization:
        'Pas de limite de batterie, pour continuer quand l’écran est éteint',
    RecordingIssue.backgroundLocation:
        'La position en permanence, pour continuer si ton téléphone ferme l’appli',
    RecordingIssue.batterySaver:
        'Économie d’énergie désactivée, pour continuer quand l’écran est éteint',
  };
  String get allow => 'Autoriser';

  // how it works
  String get howTitle => 'Fonctionnement';
  List<(String, String)> get how => const [
    (
      'Ce qui est enregistré',
      'De Démarrer à Arrêter, ton téléphone note où tu es, environ une fois par seconde. L’appli en déduit les descentes, les remontées et les pauses, et les place sur la carte. Tout reste sur ce téléphone tant que tu ne le partages ou ne le supprimes pas. Si la sauvegarde d’Android est activée, elle apporte tes journées sur ton prochain téléphone, mais ni les photos ni le groupe.',
    ),
    (
      'Qui te voit',
      'Personne, sauf si tu rejoins un groupe. Ses membres voient alors ta dernière position pendant que tu enregistres. Le serveur ne garde aucune trace de ta journée et oublie le groupe quand il se termine. Tu peux te masquer à tout moment.',
    ),
    (
      'Sans réseau',
      'Pas besoin d’internet pour enregistrer. Tes amis apparaissent là où ils étaient en dernier, et ils te retrouvent dès que tu as de nouveau du réseau.',
    ),
    (
      'Heures d’arrivée',
      'Les durées viennent d’abord de tes propres trajets en remontée, puis de ceux partagés par des groupes, puis de la carte. Seules la remontée et sa durée sont partagées, sans ton nom. Tu peux désactiver ce partage.',
    ),
    (
      'Pente',
      'Elle vient du relief et de ta propre trace. Elle ne dit rien du risque d’avalanche.',
    ),
  ];
  String get howServer => 'Ton propre serveur';
  String get howServerText =>
      'L’appli et son serveur sont open source. Le serveur est un petit programme. La page du projet explique comment l’installer.';
  String get howServerOpen => 'Ouvrir la page du projet';
  String offlineOffer(String area) => 'Enregistrer la carte : $area ?';
  String offlineOfferText(int mb) => 'Marche hors connexion, environ $mb Mo';
  String get offlineKeep => 'Enregistrer';
  String offlineLoading(String area) => 'Enregistrement de la carte : $area';
  String offlineFailed(String area) => 'Carte non enregistrée : $area';
  String get offlineFailedText => 'Réessaie avec une meilleure connexion.';
  String get offlineFullText => 'La mémoire de ton téléphone est pleine. Fais d’abord de la place.';
  String get offlineTitle => 'Carte hors connexion';
  String offlineKept(int mb, String date) => '$mb Mo, enregistrée le $date';
  String offlineKeepArea(String area, int mb) => 'Enregistrer la carte : $area, $mb Mo';
  String get offlineNowhere => 'Ouvre l’appli dans un domaine skiable pour enregistrer sa carte.';
  String get offlineContents =>
      'Routes, lieux, forêts et eau. Les ombres du relief demandent une connexion.';
  String get refresh => 'Actualiser';
  String get samsungTitle => 'Sur les téléphones Samsung';
  String get samsungText =>
      'Si une journée s’arrête quand même trop tôt : ouvre les réglages de batterie du téléphone et ajoute Ski Together aux applis jamais mises en veille.';

  // piste map
  @override
  String get pisteMap => 'Plan des pistes';
  @override
  String get normalMap => 'Carte normale';
  @override
  String pisteMapOf(String name) => 'Plan des pistes de $name';
  @override
  String pisteMapText(String host, int mb) =>
      'Vient directement de $host, environ $mb\u00A0Mo. Il marche ensuite hors connexion.';
  @override
  String get pisteMapLoad => 'Télécharger';
  @override
  String get pisteMapLoading => 'Téléchargement';
  @override
  String get pisteMapPreparing => 'Préparation du plan';
  @override
  String get pisteMapMoved => 'Le site de la station ne l’a plus à cette adresse.';
  @override
  String get pisteMapPage => 'Ouvrir la page de la station';
  @override
  String get pisteMapUnreadable =>
      'Ce téléphone n’a pas pu ouvrir le fichier. La carte normale fonctionne comme avant.';
  @override
  String get pisteMapNew => 'Ce plan est nouveau. Il ne montre pas encore les positions.';
  @override
  String pisteMapMissing(String names) => 'Pas sur ce plan : $names';
  @override
  String pisteMapCredits(String owner) => 'Plan des pistes © $owner · positions © OpenStreetMap';
  @override
  String get pisteMapNotHere => 'Tu n’es pas sur ce plan des pistes.';
  @override
  String get pisteMapHold => 'Appuie longuement sur une remontée ou une piste.';
  @override
  String get pisteMapRough =>
      'Il est dessiné, pas à l’échelle : les positions n’y sont qu’approximatives.';

  // notifications
  String get noticeChannel => 'Enregistrement';
  String get noticeChannelText => 'S’affiche pendant l’enregistrement d’une journée de ski';
  String get noticePaused => 'Enregistrement en pause';
  String get noticeNoGps => 'Enregistrement, en attente du GPS';
  String get noticeNotRecording => 'Rien n’est enregistré';
  @override
  String get noticeBatterySaverText =>
      'Quand l’écran est éteint, rien n’est enregistré et tes amis ne te voient pas. Touche pour la désactiver.';
  @override
  String get noticeBatterySaverChannel => 'Économie d’énergie';
  String get noticeSaveFailed => 'Impossible d’enregistrer : libère de la mémoire';
  String get noticeStart => 'Ta journée de ski est enregistrée au fur et à mesure';
  String noticeToTheTop(int minutes) => 'En haut dans ~$minutes min';
  String get noticeAlmostUp => 'Bientôt en haut';
  String get noticeInterrupted => 'L’enregistrement a été interrompu';
  String get noticeInterruptedText =>
      'Ton téléphone a arrêté l’appli. Touche ici pour continuer ta journée.';
  String get noticeInterruptedChannel => 'Enregistrement interrompu';
  String get noticeStillPaused => 'Encore en pause. Reprendre l’enregistrement ?';
  String get noticeStillPausedText => 'Tu es de nouveau en mouvement.';
  String get noticeStillPausedChannel => 'Enregistrement encore en pause';
  String get noticeSaved => 'Ta journée est enregistrée';
  String get noticeSavedText => 'L’enregistrement s’est terminé tout seul.';
  String get noticeSavedChannel => 'Journée enregistrée';
  String noticeMeet(String? by, String? place, {required bool moved}) => switch ((by, place)) {
    (null, null) => moved ? 'Le point de rendez-vous a changé' : 'Nouveau point de rendez-vous',
    (null, _) => moved ? 'Nouveau rendez-vous : $place' : 'Rendez-vous : $place',
    (_, null) =>
      moved ? '$by a déplacé le point de rendez-vous' : '$by a fixé un point de rendez-vous',
    (_, _) => moved ? '$by, nouveau rendez-vous : $place' : '$by, rendez-vous : $place',
  };
  String noticeMeetTime(String time) => 'Environ $time pour toi';
  String get noticeMeetTap => 'Touche ici pour le voir sur la carte';
  String get noticeMeetChannel => 'Point de rendez-vous';
  String get noticeMeetCancelled => 'Point de rendez-vous annulé';

  String noticeMessage(String by, MessageKind kind) => switch (kind) {
    MessageKind.waiting => '$by t’attend',
    MessageKind.onBreak => '$by fait une pause',
    MessageKind.goingOn => '$by repart',
    MessageKind.comeToMe => '$by : viens me rejoindre',
    MessageKind.onMyWay => '$by arrive',
  };
  String get noticeMessageChannel => 'Messages du groupe';
  String noticeHelp(String by) => '$by a besoin d’aide';
  String get noticeHelpChannel => 'Appels à l’aide';
  String get noticeHelpNoPlace => 'Position encore inconnue. Touche ici pour en savoir plus.';
  String noticeHelpOver(String by) => 'L’appel à l’aide de $by est terminé';
  String get noticeHelpOverChannel => 'Fin d’un appel à l’aide';
  String get noticeHelpLost => 'Tes amis ne voient plus ton appel à l’aide';
  String get noticeHelpLostText => 'Appelle le 112 si tu as encore besoin d’aide.';
  // While nothing is recorded, the one notification of my own call for help.
  String get noticeMyHelpNotSent => 'Appel à l’aide pas encore envoyé';
  String get noticeMyHelpNotSentText =>
      'Si c’est urgent, appelle le 112. Tes amis le sauront dès que tu auras du réseau.';
  String noticeMyHelpSent(String time) => 'Appel à l’aide envoyé à $time';
  String get noticeMyHelpSentText => 'Touche ici quand tu iras de nouveau bien.';
  String get noticeMyHelpOver => 'Ton appel à l’aide est terminé';
  String get noticeMyHelpOverText => 'Tes amis le sauront dès que tu auras du réseau.';
  String get noticeMyHelpInterrupted => 'Appel à l’aide interrompu';
  String get noticeMyHelpInterruptedText =>
      'Ton téléphone a arrêté l’appli. Touche ici pour que ton appel continue.';
  String get noticeMemberTap => 'Touche ici pour voir où';
  String get noticeSkiTimeStarted => 'Enregistrement démarré';
  String noticeSkiTimeStartedText(String from, String to) =>
      'Réglé de $from à $to. Touche ici pour voir ta journée.';
  String get noticeSkiTimeStartedChannel => 'Enregistrement démarré tout seul';
  String get noticeSkiTimeTap => 'Touche ici pour enregistrer';
  String get noticeSkiTimeTapText => 'Ton téléphone ne laisse pas l’appli démarrer toute seule.';
  String get noticeSkiTimeTapChannel => 'Rappel pour enregistrer';

  // recording by itself
  String get skiTimes => 'Enregistrement auto';
  String get skiTimesOff => 'Désactivé';
  String get everyDay => 'Tous les jours';
  String skiTimesFromTo(Set<int> days, String from, String to) => '${skiDays(days)} de $from à $to';
  String skiTimesText(Set<int> days, String from, String to) =>
      '${skiTimesFromTo(days, from, to)}, même quand l’appli est fermée.';
  String get skiTimesDays => 'Jours';
  String get skiTimesFrom => 'De';
  String get skiTimesTo => 'À';
  String get skiTimesLastDay => 'Dernier jour';
  String get skiTimesMissing => 'L’appli ne peut pas démarrer toute seule';
  String skiTimesMissingText(String from) =>
      'Tant que ce n’est pas autorisé, tu reçois à $from une notification à toucher.';
  String get skiTimesMissingNoNotice => 'Tant que ce n’est pas autorisé, touche toi-même Démarrer.';
  String get goodToKnow => 'Bon à savoir';
  List<String> skiTimesNotes(String to) => [
    'Après $to, l’enregistrement s’arrête dès que tu n’as ni skié ni pris de remontée pendant une heure.',
    'Pause et Arrêter marchent comme d’habitude. Après Arrêter, il ne reprend pas ce jour-là.',
    'Les jours sans remontée ni descente ne sont pas gardés.',
    'Pendant l’enregistrement, ton groupe voit où tu es.',
  ];
  String get skiTimesOffer => 'Démarrer tout seul demain ?';
  String get skiTimesChoose => 'Choisir l’horaire';
  String skiTimesToday(String from) => 'Démarre tout seul à $from';
  String get skiTimesTodayText => 'Touche Démarrer si tu veux commencer plus tôt.';
  String get skipToday => 'Pas aujourd’hui';
  String get skiTimesSkipped => 'Ne démarre pas tout seul aujourd’hui';
  String get skiTimesSkippedText => 'Tu peux quand même toucher Démarrer.';
  String startAfterAll(String from) => 'Si, démarrer à $from';
  String skiTimesTomorrow(String from) => 'Démarre tout seul demain à $from';
  String skiTimesNext(int weekday, String from) =>
      'Démarre tout seul ${weekdayNames[weekday - 1]} à $from';

  // quick messages and help
  String get messageTitle => 'Prévenir tes amis';
  Map<MessageKind, String> get messages => const {
    MessageKind.waiting: 'Je t’attends',
    MessageKind.onBreak: 'Je fais une pause',
    MessageKind.goingOn: 'Je repars',
    MessageKind.comeToMe: 'Viens me rejoindre',
    MessageKind.onMyWay: 'J’arrive',
  };
  String get messageSent => 'Envoyé à tes amis';
  String get helpTitle => 'Demander de l’aide';
  String call(String number) => 'Appeler le $number';
  String get helpPosition => 'Ta position à lire au téléphone';
  String get helpNoPosition => 'Recherche de ta position…';
  String north(String degrees) => 'Nord $degrees°';
  String south(String degrees) => 'Sud $degrees°';
  String east(String degrees) => 'Est $degrees°';
  String west(String degrees) => 'Ouest $degrees°';
  String helpHeight(String height) => 'Altitude $height';
  String helpAccuracy(String metres) => 'Précision $metres';
  String helpPositionOld(String ago) => 'Tu étais ici $ago';
  String get helpFriends => 'Tes amis';
  String get helpHold => 'Maintenir pour demander de l’aide';
  String get helpFriendsText =>
      'Tes amis qui enregistrent ou ont l’appli ouverte voient où tu es, si vous avez tous du réseau. Les secours ne sont pas prévenus.';
  String get helpNotSent => 'Pas encore envoyé';
  String get helpNotSentText =>
      'Tes amis ne sont pas encore au courant. Ton téléphone réessaie jusqu’à avoir du réseau. Si c’est urgent, appelle le 112.';
  String get helpNotSentKeepOpen =>
      'Tes amis ne sont pas encore au courant. Garde l’appli ouverte et l’écran allumé jusqu’à l’envoi. Si c’est urgent, appelle le 112.';
  String helpSent(String time) => 'Envoyé à $time';
  String get helpNoAnswer => 'Pas encore de réponse. Si c’est urgent, appelle le 112.';
  String get helpNoPlaceSent =>
      'Ton téléphone ne sait pas encore où tu es. Garde cette page ouverte jusqu’à ce qu’il le sache.';
  String get helpNoPlaceYet =>
      'Ton téléphone ne sait pas encore où tu es. Dès qu’il le saura, tes amis le verront aussi.';
  String get helpMoveKeepOpen =>
      'Si tu te déplaces, tes amis ne le voient que tant que cette page est ouverte.';
  String get helpLost => 'Tes amis ne voient plus ton appel';
  String get helpLostText =>
      'Tu n’es plus dans le groupe, ou il est terminé. Si tu as encore besoin d’aide, appelle le 112.';
  String get helpOver => 'Je vais bien maintenant';
  String friendNeedsHelp(String ago) => 'A demandé de l’aide $ago';
  String emergencyNumber(EmergencyNumber number) => switch (number) {
    EmergencyNumber.mountainRescue => 'Secours en montagne en Autriche',
    EmergencyNumber.europe => 'Numéro d’urgence dans toute l’Europe',
  };
  String callFailed(String number) =>
      'L’appli Téléphone ne s’est pas ouverte. Compose le $number toi-même.';
  String skiPatrol(String area) => 'Secours des pistes $area';
  String skiPatrolOwn(String area) => 'Secours des pistes $area, ton numéro';
  String get patrolHours =>
      'Les secours des pistes sont là quand les remontées tournent. Sinon, appelle le 112.';
  String patrolSource(String month) =>
      'Numéro trouvé sur le site du domaine skiable, vérifié en $month.';
  String patrolOld(String ago) => 'Ce sont les secours de l’endroit où tu étais $ago.';
  String get patrolAdd => 'Ajouter le numéro des secours des pistes';
  String get patrolOther => 'Un autre numéro sur le panneau ?';
  String get patrolChange => 'Modifier ton numéro';
  String get patrolNumber => 'Numéro';
  String get patrolHint => 'Comme sur le panneau';
  String get patrolNote =>
      'Avec l’indicatif du pays, par exemple +43, il marche aussi avec une carte SIM d’un autre pays. Il reste sur ce téléphone, même sans réseau.';
  String get youCalledForHelp => 'Tu as demandé de l’aide';
  String get helpWhere => 'Position';
  String get helpWhereUnknown => 'Son téléphone ne connaît pas sa position. Essaie de l’appeler.';
  String get youAreOnYourWay => 'Tu as dit que tu arrivais';
  String youSaid(String message) => 'Toi : $message';
  String get takeBack => 'Annuler';
}

class RouteTextsFr extends RouteTexts {
  const RouteTextsFr();

  // planning
  String get plan => 'Prévoir un itinéraire';
  String get tapGoal => 'Touche ta destination';
  String get tapStart => 'Touche ton point de départ';
  String get tapNext => 'Touche l’étape suivante';
  String get start => 'Départ';
  String get savedRoutes => 'Itinéraires enregistrés';
  String get nothingHere =>
      'Rien ici. Touche une remontée, une piste ou un refuge, ou appuie longuement sur un autre endroit.';
  String get full => 'Cet itinéraire est assez long.';
  String down(String lift) => '$lift en descente';
  String about(String duration, String until) => 'environ $duration, jusqu’à\u00A0$until';
  String hard(String distance, Difficulty hardest, {required bool ungroomed}) =>
      '$distance sur ${S.pisteKind(hardest, ungroomed: ungroomed)}';

  // saving and sharing
  String get share => 'Partager avec le groupe';
  String get shareTitle => 'Partager l’itinéraire';
  String get save => 'Enregistrer';
  String get saveTitle => 'Enregistrer l’itinéraire';
  String get onlyMe => 'Juste pour moi';
  String get name => 'Nom';
  String get nameDefault => 'Notre itinéraire';
  String get setOff => 'Départ à quelle heure ?';
  String get now => 'Maintenant';
  String get otherTime => 'Autre heure';
  String tomorrow(String time) => 'Demain $time';
  String get groupEndsBefore => 'Le groupe se termine avant.';
  String get shared => 'Tout le groupe voit maintenant l’itinéraire.';
  String get everybody => 'Tout le monde';
  String get onlyNear => 'Seulement ceux près de toi';
  String who(List<String> names) =>
      names.length <= 3 ? S.listOf(names) : '${names.length} personnes';
  String shareWith(String who) => 'Partager avec $who';
  String sharedWith(String who) => 'Partagé avec $who.';
  String get saved => 'Itinéraire enregistré.';
  String get deleteTitle => 'Supprimer cet itinéraire ?';
  String get deleteKeep => 'Garder';

  // on the way
  String next(String name) => 'Ensuite : $name';
  String last(String name) => 'Dernier : $name';
  String first(String name) => 'Départ : $name';
  String until(String name, String time) => '$name, jusqu’à\u00A0$time';
  String get done => 'Itinéraire terminé';
  String get theEnd => 'Fin';
  String get loading => 'Recherche du chemin';
  String get unknown => 'Pas encore sur ta carte';
  String get remove => 'Retirer l’itinéraire';
  String get removed => 'Itinéraire retiré.';
  String get removeMine => 'Retirer de ma carte';
  String get removedMine => 'Retiré de ta carte seulement.';
  String get removeForAll => 'Retirer pour tout le monde';
  String get everybodyHasIt => 'Tout le groupe l’a.';
  String get showGroups => 'Afficher l’itinéraire du groupe';
  String get passed => 'Fait';

  // the way to a hut, lift or piste
  String get here => 'Itinéraire jusqu’ici';
  String get addStop => 'Ajouter une étape';
  String get addHere => 'Ajouter';
  String get changeStart => 'Changer le départ';
  String get replaced => 'Itinéraire remplacé.';
  String get added => 'Ajouté à l’itinéraire.';
  String get changedMine => 'Modifié sur ta carte seulement.';
  String get shareChanged => 'Partager';
  String get endsThere => 'L’itinéraire s’arrête déjà là.';
  String get savePlace => 'Enregistrer cet endroit';
  String get savePlaceTitle => 'Enregistrer l’endroit';
  String get deletePlace => 'Supprimer cet endroit';
  String get placeDeleted => 'Endroit supprimé.';

  // back to the others
  String get backToGroup => 'Retour au groupe';
  String get backToRoute => 'Retour à l’itinéraire';
  String get catchThem => 'Rattrape-les ici';
  String get goOnFrom => 'Continue d’ici';
  String get theGroup => 'Le groupe';
  String get noWayBack => 'Aucun chemin de retour. Ta position est-elle bonne ?';
  String onPiste(String piste) => 'Sur ${TextsFr._piste(piste)}';
  String pisteStart(String piste) => 'Début ${TextsFr._of(piste)}';
  String pisteEnd(String piste) => 'Fin ${TextsFr._of(piste)}';
  String get walk => 'À pied';
  String onFoot(String distance) => '$distance à pied';
}
