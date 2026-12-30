/// Every text of the two pages in the browser, in all their languages. Used by the
/// server and by the scripts in `web/`. The words are those of the app, see
/// `docs/TRANSLATING.md`.
library;

import 'package:ski_core/ski_core.dart';

/// Friends are addressed as friends: du, tu, tu, je. A status says nothing that depends on
/// whether somebody is a man or a woman.
class Texts {
  /// [language] is one of [languages]; anything else is shown in English.
  const Texts(this.language);

  /// The best of our languages for somebody whose browser asks for [accepted], a header
  /// such as `de-AT,de;q=0.9,en;q=0.8`.
  factory Texts.accepted(String? accepted) {
    var best = 'en', most = 0.0;
    for (final part in (accepted ?? '').split(',')) {
      final [tag, ...settings] = [for (final s in part.split(';')) s.trim().toLowerCase()];
      final language = tag.split('-').first;
      if (!languages.contains(language)) continue;
      var weight = 1.0;
      for (final s in settings) {
        if (s.startsWith('q=')) weight = double.tryParse(s.substring(2)) ?? 0;
      }
      if (weight > most) (best, most) = (language, weight);
    }
    return Texts(best);
  }

  static const languages = ['en', 'de', 'fr', 'it', 'nl'];

  final String language;

  String _({
    required String en,
    required String de,
    required String fr,
    required String it,
    required String nl,
  }) => switch (language) {
    'de' => de,
    'fr' => fr,
    'it' => it,
    'nl' => nl,
    _ => en,
  };

  // ------------------------------------------------------------ both pages

  String join(String group) => _(
    en: 'Join $group',
    de: '$group beitreten',
    fr: 'Rejoindre $group',
    it: 'Unisciti a $group',
    nl: 'Meedoen met $group',
  );

  String get followInBrowser => _(
    en: 'Follow in the browser',
    de: 'Im Browser folgen',
    fr: 'Suivre dans le navigateur',
    it: 'Segui nel browser',
    nl: 'Volgen in de browser',
  );

  String get getApp => _(
    en: 'Get the app',
    de: 'App holen',
    fr: 'Installer l’appli',
    it: 'Installa l’app',
    nl: 'App installeren',
  );

  String get inviteOver => _(
    en: 'This invite is not valid any more',
    de: 'Diese Einladung gilt nicht mehr',
    fr: 'Cette invitation n’est plus valable',
    it: 'Questo invito non è più valido',
    nl: 'Deze uitnodiging is niet meer geldig',
  );

  String get inviteOverWhy => _(
    en: 'The group has ended or the link is incomplete. Ask your friends for a new one.',
    de: 'Die Gruppe ist zu Ende oder der Link ist unvollständig. Bitte deine Freunde um einen neuen.',
    fr: 'Le groupe est terminé ou le lien est incomplet. Demande un nouveau lien à tes amis.',
    it: 'Il gruppo è terminato o il link è incompleto. Chiedine uno nuovo ai tuoi amici.',
    nl: 'De groep is afgelopen of de link is niet compleet. Vraag je vrienden om een nieuwe.',
  );

  // ----------------------------------------------------------- invite page

  String get joinWhy => _(
    en: 'See where your friends are on the slopes, and meet up without phoning around.',
    de: 'Sieh, wo deine Freunde auf der Piste sind, und trefft euch, ohne herumzutelefonieren.',
    fr: 'Vois où sont tes amis sur les pistes et retrouvez-vous sans passer dix coups de fil.',
    it: 'Guarda dove sono i tuoi amici sulle piste e trovatevi senza mille telefonate.',
    nl: 'Zie waar je vrienden op de piste zijn en spreek af zonder rond te bellen.',
  );

  String get joinButton =>
      _(en: 'Join', de: 'Beitreten', fr: 'Rejoindre', it: 'Unisciti', nl: 'Meedoen');

  String get noAppYet => _(
    en: "I don't have the app yet",
    de: 'Ich habe die App noch nicht',
    fr: 'Je n’ai pas encore l’appli',
    it: 'Non ho ancora l’app',
    nl: 'Ik heb de app nog niet',
  );

  String get onlyWatch => _(
    en: 'Only want to watch?',
    de: 'Nur zuschauen?',
    fr: 'Juste regarder\u00a0?',
    it: 'Vuoi solo guardare?',
    nl: 'Alleen kijken?',
  );

  String threeSteps(String group) => _(
    en: 'Three steps to $group. Free, no account.',
    de: 'Drei Schritte zu $group. Kostenlos, ohne Konto.',
    fr: 'Trois étapes pour rejoindre $group. Gratuit, sans compte.',
    it: 'Tre passaggi per unirti a $group. Gratis, senza account.',
    nl: 'Drie stappen naar $group. Gratis, zonder account.',
  );

  String get downloadTitle => _(
    en: 'Download Ski Together',
    de: 'Lade Ski Together herunter',
    fr: 'Télécharge Ski Together',
    it: 'Scarica Ski Together',
    nl: 'Download Ski Together',
  );

  String get download =>
      _(en: 'Download', de: 'Herunterladen', fr: 'Télécharger', it: 'Scarica', nl: 'Downloaden');

  // Words between asterisks are bold. They are what the phone itself shows there.

  String get downloadWarning => _(
    en:
        'Your browser may warn you, as it does with apps from outside the Play Store. '
        'Tap *Download anyway*.',
    de:
        'Dein Browser warnt vielleicht, wie bei jeder App von außerhalb des Play Store. '
        'Tippe auf *Trotzdem herunterladen*.',
    fr:
        'Ton navigateur t’avertira peut-être, comme pour toute appli hors du Play Store. '
        'Touche *Télécharger quand même*.',
    it:
        'Il browser potrebbe avvisarti, come per ogni app che non arriva dal Play Store. '
        'Tocca *Scarica comunque*.',
    nl:
        'Je browser waarschuwt misschien, zoals bij elke app van buiten de Play Store. '
        'Tik op *Toch downloaden*.',
  );

  String get openDownloadTitle => _(
    en: 'Open the download',
    de: 'Öffne den Download',
    fr: 'Ouvre le fichier téléchargé',
    it: 'Apri il file scaricato',
    nl: 'Open de download',
  );

  String get openDownload => _(
    en: 'If your phone asks, allow your browser to install apps. Then tap *Install*.',
    de:
        'Falls dein Handy fragt, erlaube deinem Browser, Apps zu installieren. '
        'Tippe dann auf *Installieren*.',
    fr:
        'Si ton téléphone le demande, autorise ton navigateur à installer des applis. '
        'Touche ensuite *Installer*.',
    it:
        'Se il telefono te lo chiede, consenti al browser di installare app. '
        'Poi tocca *Installa*.',
    nl:
        'Als je telefoon erom vraagt, sta je browser dan toe om apps te installeren. '
        'Tik daarna op *Installeren*.',
  );

  String get openAppTitle => _(
    en: 'Open Ski Together',
    de: 'Öffne Ski Together',
    fr: 'Ouvre Ski Together',
    it: 'Apri Ski Together',
    nl: 'Open Ski Together',
  );

  String openApp(String group) => _(
    en: 'It asks you to join $group. If not, tap the invite link again.',
    de: 'Die App fragt, ob du $group beitreten willst. Falls nicht, tippe noch mal auf den Einladungslink.',
    fr: 'L’appli te propose de rejoindre $group. Sinon, touche encore une fois le lien d’invitation.',
    it: 'L’app ti chiede se vuoi unirti a $group. Se non lo fa, tocca di nuovo il link d’invito.',
    nl: 'De app vraagt of je wilt meedoen met $group. Zo niet, tik dan nog eens op de uitnodigingslink.',
  );

  String get noDownload => _(
    en: "Can't find the download?",
    de: 'Du findest den Download nicht?',
    fr: 'Tu ne trouves pas le fichier\u00a0?',
    it: 'Non trovi il file?',
    nl: 'Kun je de download niet vinden?',
  );

  String get noDownloadLook => _(
    en:
        'Swipe down from the top of the screen and tap *ski-together.apk*. '
        'It is also in the *Downloads* folder of your phone.',
    de:
        'Wische vom oberen Rand des Bildschirms nach unten und tippe auf *ski-together.apk*. '
        'Die Datei liegt auch im Ordner *Downloads* auf deinem Handy.',
    fr:
        'Balaie l’écran du haut vers le bas et touche *ski-together.apk*. '
        'Le fichier est aussi dans le dossier *Téléchargements* de ton téléphone.',
    it:
        'Scorri verso il basso dal bordo superiore dello schermo e tocca *ski-together.apk*. '
        'Il file è anche nella cartella *Download* del telefono.',
    nl:
        'Veeg vanaf de bovenkant van het scherm omlaag en tik op *ski-together.apk*. '
        'Het bestand staat ook in de map *Downloads* op je telefoon.',
  );

  String get noDownloadAgain => _(
    en:
        'Nothing there? Tap Download again, or open the invite link in another browser, '
        'such as Chrome.',
    de:
        'Nichts da? Tippe noch mal auf „Herunterladen“ oder öffne den Einladungslink in einem '
        'anderen Browser, zum Beispiel Chrome.',
    fr:
        'Toujours rien\u00a0? Touche encore «\u00a0Télécharger\u00a0» ou ouvre le lien '
        'd’invitation dans un autre navigateur, par exemple Chrome.',
    it:
        'Non c’è niente? Tocca di nuovo “Scarica” o apri il link d’invito in un altro browser, '
        'per esempio Chrome.',
    nl:
        'Niets te zien? Tik nog eens op ‘Downloaden’ of open de uitnodigingslink in een andere '
        'browser, bijvoorbeeld Chrome.',
  );

  String get blocked => _(
    en: 'Your phone blocks it?',
    de: 'Dein Handy blockiert die App?',
    fr: 'Ton téléphone bloque l’appli\u00a0?',
    it: 'Il telefono blocca l’app?',
    nl: 'Blokkeert je telefoon de app?',
  );

  String get blockedHelp => _(
    en:
        'On Samsung phones, open Settings, *Security and privacy*, *Auto Blocker* and turn it '
        'off. Install the app, then turn it on again.',
    de:
        'Auf Samsung-Handys: Öffne die Einstellungen, *Sicherheit und Datenschutz*, '
        '*Automatische Sperre* und schalte sie aus. Installiere die App und schalte sie danach '
        'wieder ein.',
    fr:
        'Sur un téléphone Samsung, ouvre Paramètres, *Sécurité et confidentialité*, '
        '*Bloqueur automatique* et désactive-le. Installe l’appli, puis réactive-le.',
    it:
        'Sui telefoni Samsung apri Impostazioni, *Sicurezza e privacy*, *Blocco automatico* e '
        'disattivalo. Installa l’app, poi riattivalo.',
    nl:
        'Op Samsung-telefoons: open Instellingen, *Beveiliging en privacy*, '
        '*Automatisch blokkeren* en zet het uit. Installeer de app en zet het daarna weer aan.',
  );

  String get installed => _(
    en: 'Already installed?',
    de: 'Schon installiert?',
    fr: 'Déjà installée\u00a0?',
    it: 'Già installata?',
    nl: 'Al geïnstalleerd?',
  );

  // ----------------------------------------------- front page of the server

  String get aboutServer => _(
    en:
        "This is a group server for Ski Together, an open-source ski tracker. Type this page's "
        'address into the app to create a group here.',
    de:
        'Das ist ein Gruppen-Server für Ski Together, einen quelloffenen Ski-Tracker. Gib die '
        'Adresse dieser Seite in der App ein, um hier eine Gruppe zu erstellen.',
    fr:
        'Voici un serveur de groupes pour Ski Together, un tracker de ski open source. Saisis '
        'l’adresse de cette page dans l’appli pour créer un groupe ici.',
    it:
        'Questo è un server di gruppi per Ski Together, un ski tracker open source. Inserisci '
        'l’indirizzo di questa pagina nell’app per creare qui un gruppo.',
    nl:
        'Dit is een groepsserver voor Ski Together, een opensource-skitracker. Typ het adres van '
        'deze pagina in de app om hier een groep te maken.',
  );

  String get aboutProject => _(
    en: 'About the project',
    de: 'Über das Projekt',
    fr: 'À propos du projet',
    it: 'Informazioni sul progetto',
    nl: 'Over het project',
  );

  // ------------------------------------------ follow page, before following

  String get followWhy => _(
    en: 'See on the map where your friends are. No app, no account.',
    de: 'Sieh auf der Karte, wo deine Freunde sind. Ohne App, ohne Konto.',
    fr: 'Vois sur la carte où sont tes amis. Sans appli, sans compte.',
    it: 'Guarda sulla mappa dove sono i tuoi amici. Senza app, senza account.',
    nl: 'Zie op de kaart waar je vrienden zijn. Zonder app, zonder account.',
  );

  String get yourName =>
      _(en: 'Your name', de: 'Dein Name', fr: 'Ton prénom', it: 'Il tuo nome', nl: 'Je naam');

  String get nameMissing => _(
    en: 'Please type your name.',
    de: 'Bitte gib deinen Namen ein.',
    fr: 'Saisis ton prénom.',
    it: 'Scrivi il tuo nome.',
    nl: 'Typ eerst je naam.',
  );

  String get whatFriendsSee => _(
    en: 'Your friends see your name. They see where you are only if you share it.',
    de: 'Deine Freunde sehen deinen Namen. Wo du bist, sehen sie nur, wenn du es teilst.',
    fr: 'Tes amis voient ton prénom. Ils ne voient où tu es que si tu le partages.',
    it: 'I tuoi amici vedono il tuo nome. Vedono dove sei solo se lo condividi.',
    nl: 'Je vrienden zien je naam. Waar je bent, zien ze alleen als je dat deelt.',
  );

  String get withAndroid => _(
    en: 'Skiing with an Android phone?',
    de: 'Mit Android-Handy auf der Piste?',
    fr: 'Tu skies avec un téléphone Android\u00a0?',
    it: 'Scii con un telefono Android?',
    nl: 'Ski je met een Android-telefoon?',
  );

  String get noScript => _(
    en: 'This page needs JavaScript.',
    de: 'Diese Seite braucht JavaScript.',
    fr: 'Cette page a besoin de JavaScript.',
    it: 'Questa pagina ha bisogno di JavaScript.',
    nl: 'Deze pagina heeft JavaScript nodig.',
  );

  // --------------------------------------------------------- while following

  /// What went wrong, by the code that the server sends; `offline` when it was not reached.
  String failure(String code) => switch (code) {
    'offline' => _(
      en: 'No connection. Please try again.',
      de: 'Keine Verbindung. Versuch es noch mal.',
      fr: 'Pas de connexion. Réessaie.',
      it: 'Nessuna connessione. Riprova.',
      nl: 'Geen verbinding. Probeer het nog eens.',
    ),
    'not_found' => inviteOver,
    'group_full' => _(
      en: 'This group is full.',
      de: 'Diese Gruppe ist voll.',
      fr: 'Ce groupe est complet.',
      it: 'Questo gruppo è al completo.',
      nl: 'Deze groep is vol.',
    ),
    'too_many_requests' => _(
      en: 'Too many attempts. Wait a minute and try again.',
      de: 'Zu viele Versuche. Warte eine Minute und versuch es noch mal.',
      fr: 'Trop d’essais. Attends une minute et réessaie.',
      it: 'Troppi tentativi. Aspetta un minuto e riprova.',
      nl: 'Te veel pogingen. Wacht een minuut en probeer het nog eens.',
    ),
    _ => _(
      en: 'The server has a problem. Try again in a moment.',
      de: 'Der Server hat ein Problem. Versuch es gleich noch mal.',
      fr: 'Le serveur a un problème. Réessaie dans un instant.',
      it: 'Il server ha un problema. Riprova tra poco.',
      nl: 'De server heeft een probleem. Probeer het zo nog eens.',
    ),
  };

  /// When joining failed for a reason that nobody knows, such as a browser that is too old.
  String get didNotWork => _(
    en: 'That did not work. Try again in a moment. If it keeps failing, reload the page or update your phone.',
    de: 'Das hat nicht geklappt. Versuch es gleich noch mal. Klappt es dann immer noch nicht, lade die Seite neu oder aktualisiere dein Handy.',
    fr: 'Ça n’a pas marché. Réessaie dans un instant. Si ça ne marche toujours pas, recharge la page ou mets ton téléphone à jour.',
    it: 'Non ha funzionato. Riprova tra poco. Se non funziona ancora, ricarica la pagina o aggiorna il telefono.',
    nl: 'Dat werkte niet. Probeer het zo nog eens. Lukt het nog steeds niet, laad de pagina dan opnieuw of werk je telefoon bij.',
  );

  String get showEverybody => _(
    en: 'Show everybody',
    de: 'Alle zeigen',
    fr: 'Voir tout le monde',
    it: 'Mostra tutti',
    nl: 'Iedereen tonen',
  );

  String get outOfGroup => _(
    en: 'You are not in this group any more. It has ended, or you were taken out.',
    de: 'Du bist nicht mehr in dieser Gruppe. Sie ist zu Ende oder du wurdest entfernt.',
    fr: 'Tu n’es plus dans ce groupe. Il est terminé ou on t’en a retiré.',
    it: 'Non sei più in questo gruppo. È terminato oppure ti hanno rimosso.',
    nl: 'Je zit niet meer in deze groep. De groep is afgelopen of je bent verwijderd.',
  );

  String get noConnection => _(
    en: 'No connection. Showing the last known positions.',
    de: 'Keine Verbindung. Du siehst die letzten bekannten Standorte.',
    fr: 'Pas de connexion. Voici les dernières positions connues.',
    it: 'Nessuna connessione. Vedi le ultime posizioni note.',
    nl: 'Geen verbinding. Je ziet de laatst bekende locaties.',
  );

  String get you => _(en: 'You', de: 'Du', fr: 'Toi', it: 'Tu', nl: 'Jij');

  String following(String name) => _(
    en: 'Following $name',
    de: 'Du folgst $name',
    fr: 'Tu suis $name',
    it: 'Stai seguendo $name',
    nl: 'Je volgt $name',
  );

  String get nobodyYet => _(
    en: 'Nobody else is here yet.',
    de: 'Noch niemand sonst da.',
    fr: 'Personne d’autre pour l’instant.',
    it: 'Non c’è ancora nessun altro.',
    nl: 'Er is nog niemand anders.',
  );

  String get inviteFriends => _(
    en: 'Invite friends',
    de: 'Freunde einladen',
    fr: 'Inviter des amis',
    it: 'Invita amici',
    nl: 'Vrienden uitnodigen',
  );

  String alsoInBrowser(String names) => _(
    en: 'Also following in the browser: $names',
    de: 'Auch im Browser dabei: $names',
    fr: 'Aussi dans le navigateur\u00a0: $names',
    it: 'Anche nel browser: $names',
    nl: 'Ook in de browser: $names',
  );

  String get meetingPoint => _(
    en: 'Meeting point',
    de: 'Treffpunkt',
    fr: 'Point de rendez-vous',
    it: 'Punto d’incontro',
    nl: 'Afspreekpunt',
  );

  /// "Meet here at 12:40, set by Mia". No [name] when it is not known any more.
  String meetHere({String? at, String? name, bool own = false}) {
    final time = at == null
        ? ''
        : _(en: ' at $at', de: ' um $at', fr: ' à $at', it: ' alle $at', nl: ' om $at');
    final by = own
        ? _(
            en: ', set by you',
            de: ', von dir',
            fr: ', choisi par toi',
            it: ', scelto da te',
            nl: ', gekozen door jou',
          )
        : name == null
        ? ''
        : _(
            en: ', set by $name',
            de: ', von $name',
            fr: ', choisi par $name',
            it: ', scelto da $name',
            nl: ', gekozen door $name',
          );
    final here = _(
      en: 'Meet here',
      de: 'Treffen hier',
      fr: 'Rendez-vous ici',
      it: 'Ritrovo qui',
      nl: 'Hier afspreken',
    );
    return '$here$time$by';
  }

  /// The name of a meeting point. The app sends the names it makes up in English, so that
  /// everybody can read them in their own language; what somebody typed stays as it is.
  String meetTitle(String label) {
    if (label.isEmpty) return meetingPoint;
    if (_ownNames[label] case final name?) return name;
    if (_topOf.firstMatch(label)?[1] case final lift?) {
      return _(
        en: label,
        de: 'Bergstation $lift',
        fr: 'Arrivée $lift',
        it: 'Stazione a monte $lift',
        nl: 'Bergstation $lift',
      );
    }
    if (_bottomOf.firstMatch(label)?[1] case final lift?) {
      return _(
        en: label,
        de: 'Talstation $lift',
        fr: 'Départ $lift',
        it: 'Stazione a valle $lift',
        nl: 'Dalstation $lift',
      );
    }
    if (_crossing.firstMatch(label) case final m?) {
      final one = _withinSentence(m[1]!), other = _withinSentence(m[2]!);
      return _(
        en: label,
        de: 'Wo $one auf $other trifft',
        fr: 'Où $one rejoint $other',
        it: 'Dove $one incontra $other',
        nl: 'Waar $one en $other samenkomen',
      );
    }
    return _pisteTitle(label);
  }

  Map<String, String> get _ownNames => {
    'Meeting point': meetingPoint,
    'Piste without a name': _(
      en: 'Piste without a name',
      de: 'Piste ohne Namen',
      fr: 'Piste sans nom',
      it: 'Pista senza nome',
      nl: 'Piste zonder naam',
    ),
    'Hut': _(en: 'Hut', de: 'Hütte', fr: 'Refuge', it: 'Rifugio', nl: 'Hut'),
    'Restaurant': language == 'it' ? 'Ristorante' : 'Restaurant',
    'Café': language == 'it' ? 'Caffè' : 'Café',
    'Toilets': _(en: 'Toilets', de: 'WC', fr: 'Toilettes', it: 'Bagni', nl: 'Toiletten'),
  };

  static final _topOf = RegExp(r'^Top of (.+)$');
  static final _bottomOf = RegExp(r'^Bottom of (.+)$');
  static final _crossing = RegExp(r'^Where (.+) meets (.+)$');
  static final _numbered = RegExp(r'^[Pp]iste (\d.*)$');

  String _pisteTitle(String name) => switch (_numbered.firstMatch(name)?[1]) {
    final number? => _(
      en: name,
      de: 'Piste $number',
      fr: 'Piste $number',
      it: 'Pista $number',
      nl: 'Piste $number',
    ),
    _ => name,
  };

  String _withinSentence(String name) => switch (_numbered.firstMatch(name)?[1]) {
    final number? => _(
      en: name,
      de: 'Piste $number',
      fr: 'la piste $number',
      it: 'la pista $number',
      nl: 'piste $number',
    ),
    _ => name,
  };

  String get route => _(en: 'Route', de: 'Route', fr: 'Itinéraire', it: 'Percorso', nl: 'Route');

  // sharing the own location

  String get share => _(
    en: 'Share my location',
    de: 'Meinen Standort teilen',
    fr: 'Partager ma position',
    it: 'Condividi la mia posizione',
    nl: 'Mijn locatie delen',
  );

  String get shareNote => _(
    en: 'Only while this page is open. After that your friends see your last position for 10 more minutes.',
    de: 'Nur solange diese Seite offen ist. Danach sehen deine Freunde noch 10 Minuten deinen letzten Standort.',
    fr: 'Seulement tant que cette page est ouverte. Ensuite, tes amis voient encore ta dernière position pendant 10 minutes.',
    it: 'Solo finché questa pagina è aperta. Poi i tuoi amici vedono la tua ultima posizione per altri 10 minuti.',
    nl: 'Alleen zolang deze pagina open is. Daarna zien je vrienden nog 10 minuten je laatste locatie.',
  );

  String get sharing => _(
    en: 'Sharing your location',
    de: 'Dein Standort wird geteilt',
    fr: 'Ta position est partagée',
    it: 'La tua posizione è condivisa',
    nl: 'Je locatie wordt gedeeld',
  );

  /// Sharing is on, but the server has no place of this phone.
  String get notSeen => _(
    en: 'Your friends can’t see you right now',
    de: 'Deine Freunde sehen dich gerade nicht',
    fr: 'Tes amis ne te voient pas en ce moment',
    it: 'In questo momento i tuoi amici non ti vedono',
    nl: 'Je vrienden zien je nu niet',
  );

  String get sharingNote => _(
    en: 'When your phone locks, your friends see your last position for 10 more minutes. Tap here to stop now.',
    de: 'Wenn dein Handy sich sperrt, sehen deine Freunde noch 10 Minuten deinen letzten Standort. Tippe hier, um das Teilen sofort zu beenden.',
    fr: 'Quand ton téléphone se verrouille, tes amis voient encore ta dernière position pendant 10 minutes. Touche ici pour arrêter tout de suite.',
    it: 'Quando il telefono si blocca, i tuoi amici vedono la tua ultima posizione per altri 10 minuti. Tocca qui per smettere subito.',
    nl: 'Als je telefoon vergrendelt, zien je vrienden nog 10 minuten je laatste locatie. Tik hier om nu te stoppen.',
  );

  String get stillShared => _(
    en: 'No connection. Your friends still see your last position for now.',
    de: 'Keine Verbindung. Deine Freunde sehen vorerst noch deinen letzten Standort.',
    fr: 'Pas de connexion. Tes amis voient encore ta dernière position pour l’instant.',
    it: 'Nessuna connessione. Per ora i tuoi amici vedono ancora la tua ultima posizione.',
    nl: 'Geen verbinding. Je vrienden zien voorlopig nog je laatste locatie.',
  );

  String get notAllowed => _(
    en: 'Your browser did not allow it. Allow location for this page, then tap here.',
    de: 'Dein Browser hat es nicht erlaubt. Erlaube dieser Seite den Standort und tippe dann hier.',
    fr: 'Ton navigateur ne l’a pas permis. Autorise la position pour cette page, puis touche ici.',
    it: 'Il browser non lo ha permesso. Consenti la posizione a questa pagina, poi tocca qui.',
    nl: 'Je browser stond het niet toe. Sta locatie toe voor deze pagina en tik dan hier.',
  );

  String get stillLooking => _(
    en: 'Still looking for your position. It works best outside.',
    de: 'Dein Standort wird noch gesucht. Draußen klappt es am besten.',
    fr: 'Recherche de ta position en cours. Ça marche mieux dehors.',
    it: 'Sto ancora cercando la tua posizione. All’aperto funziona meglio.',
    nl: 'Je locatie wordt nog gezocht. Buiten werkt het het best.',
  );

  // menu

  String get more => _(en: 'More', de: 'Mehr', fr: 'Plus', it: 'Altro', nl: 'Meer');

  String get close => _(en: 'Close', de: 'Schließen', fr: 'Fermer', it: 'Chiudi', nl: 'Sluiten');

  /// The words of the iPhone, which has a button of this name.
  String get homeScreen => _(
    en: 'Add to Home Screen',
    de: 'Zum Home-Bildschirm',
    fr: 'Sur l’écran d’accueil',
    it: 'Aggiungi alla schermata Home',
    nl: 'Zet op beginscherm',
  );

  String get homeScreenApple => _(
    en:
        'Tap Share in your browser, then "$homeScreen". '
        'It asks for your name once more.',
    de:
        'Tippe in deinem Browser auf „Teilen“, dann auf „$homeScreen“. '
        'Dort gibst du deinen Namen noch einmal ein.',
    fr:
        'Touche «\u00a0Partager\u00a0» dans ton navigateur, puis «\u00a0$homeScreen\u00a0». '
        'Ton prénom te sera demandé encore une fois.',
    it:
        'Tocca “Condividi” nel browser, poi “$homeScreen”. '
        'Ti verrà chiesto di nuovo il nome.',
    nl:
        'Tik in je browser op ‘Deel’ en dan op ‘$homeScreen’. '
        'Daar typ je nog één keer je naam.',
  );

  String get homeScreenOther => _(
    en: 'Open the menu of your browser, then "Add to Home screen".',
    de: 'Öffne das Menü deines Browsers und füge die Seite zum Startbildschirm hinzu.',
    fr: 'Ouvre le menu de ton navigateur et ajoute la page à l’écran d’accueil.',
    it: 'Apri il menu del browser e aggiungi la pagina alla schermata Home.',
    nl: 'Open het menu van je browser en voeg de pagina toe aan je startscherm.',
  );

  String get stopFollowing => _(
    en: 'Stop following',
    de: 'Nicht mehr folgen',
    fr: 'Ne plus suivre',
    it: 'Non seguire più',
    nl: 'Niet meer volgen',
  );

  String get stopFollowingSure => _(
    en: 'Tap again to stop following',
    de: 'Noch mal tippen, um nicht mehr zu folgen',
    fr: 'Touche encore pour ne plus suivre',
    it: 'Tocca di nuovo per non seguire più',
    nl: 'Tik nog eens om niet meer te volgen',
  );

  String get linkCopied => _(
    en: 'Link copied',
    de: 'Link kopiert',
    fr: 'Lien copié',
    it: 'Link copiato',
    nl: 'Link gekopieerd',
  );

  /// Where the shape of the mountains on the map comes from.
  String get terrain => _(en: 'Terrain', de: 'Gelände', fr: 'Relief', it: 'Rilievo', nl: 'Terrein');

  // ------------------------------------------ messages and calls for help

  // In the words of the app, see `app/lib/ui/strings.dart` and its translations.

  String message(MessageKind kind) => switch (kind) {
    MessageKind.waiting => _(
      en: 'Waiting for you',
      de: 'Ich warte auf dich',
      fr: 'Je t’attends',
      it: 'Ti aspetto',
      nl: 'Ik wacht op je',
    ),
    MessageKind.onBreak => _(
      en: 'Having a break',
      de: 'Ich mache Pause',
      fr: 'Je fais une pause',
      it: 'Faccio una pausa',
      nl: 'Ik neem pauze',
    ),
    MessageKind.goingOn => _(
      en: 'Moving on',
      de: 'Ich fahre weiter',
      fr: 'Je repars',
      it: 'Riparto',
      nl: 'Ik ga verder',
    ),
    MessageKind.comeToMe => _(
      en: 'Come to me',
      de: 'Komm zu mir',
      fr: 'Viens me rejoindre',
      it: 'Vieni da me',
      nl: 'Kom naar mij',
    ),
    MessageKind.onMyWay => _(
      en: 'On my way',
      de: 'Ich bin unterwegs',
      fr: 'J’arrive',
      it: 'Arrivo',
      nl: 'Ik kom eraan',
    ),
  };

  String needsHelp(String by) => _(
    en: '$by needs help',
    de: '$by braucht Hilfe',
    fr: '$by a besoin d’aide',
    it: '$by ha bisogno di aiuto',
    nl: '$by heeft hulp nodig',
  );

  String peopleNeedHelp(int n) => _(
    en: '$n people need help',
    de: '$n Leute brauchen Hilfe',
    fr: '$n personnes ont besoin d’aide',
    it: '$n persone hanno bisogno di aiuto',
    nl: '$n mensen hebben hulp nodig',
  );

  /// 112 is answered where the phone is, which may be far from whoever needs help.
  String get nameTheCountry => _(
    en: 'On the phone, say in which country help is needed and give the coordinates.',
    de: 'Sag am Telefon, in welchem Land Hilfe gebraucht wird, und nenne die Koordinaten.',
    fr: 'Au téléphone, dis dans quel pays il faut de l’aide et donne les coordonnées.',
    it: 'Al telefono, di’ in quale Paese serve aiuto e dai le coordinate.',
    nl: 'Zeg aan de telefoon in welk land hulp nodig is en geef de coördinaten.',
  );

  String friendNeedsHelp(String span) => _(
    en: 'Needs help, called ${ago(span)}',
    de: 'Braucht Hilfe, ${ago(span)} gerufen',
    fr: 'A demandé de l’aide ${ago(span)}',
    it: 'Ha bisogno di aiuto, chiesto ${ago(span)}',
    nl: 'Heeft hulp nodig, gevraagd ${ago(span)}',
  );

  String isOnTheWay(String by) => _(
    en: '$by is on the way',
    de: '$by ist unterwegs',
    fr: '$by arrive',
    it: '$by sta arrivando',
    nl: '$by komt eraan',
  );

  String get youAreOnYourWay => _(
    en: 'You have said that you are on your way',
    de: 'Du hast gesagt, dass du unterwegs bist',
    fr: 'Tu as dit que tu arrivais',
    it: 'Hai detto che stai arrivando',
    nl: 'Je hebt gezegd dat je onderweg bent',
  );

  String get helpWhereUnknown => _(
    en: 'Their phone does not know where they are. Try to call them.',
    de: 'Das Handy kennt seinen Standort nicht. Versuch dort anzurufen.',
    fr: 'Son téléphone ne connaît pas sa position. Essaie de l’appeler.',
    it: 'Il suo telefono non conosce la posizione. Prova a chiamare.',
    nl: 'De telefoon kent zijn locatie niet. Probeer te bellen.',
  );

  String call(String number) => _(
    en: 'Call $number',
    de: '$number anrufen',
    fr: 'Appeler le $number',
    it: 'Chiama il $number',
    nl: '$number bellen',
  );

  String emergencyNumber(EmergencyNumber number) => switch (number) {
    EmergencyNumber.europe => _(
      en: 'Emergency number all over Europe',
      de: 'Notruf in ganz Europa',
      fr: 'Numéro d’urgence dans toute l’Europe',
      it: 'Numero di emergenza in tutta Europa',
      nl: 'Noodnummer in heel Europa',
    ),
    EmergencyNumber.mountainRescue => _(
      en: 'Mountain rescue in Austria',
      de: 'Bergrettung in Österreich',
      fr: 'Secours en montagne en Autriche',
      it: 'Soccorso alpino in Austria',
      nl: 'Bergredding in Oostenrijk',
    ),
  };

  /// "North 47.01234°, East 10.12345°", to read out to the rescue service.
  String coordinates(double lat, double lon) {
    final north = lat < 0
        ? _(en: 'South', de: 'Süd', fr: 'Sud', it: 'Sud', nl: 'Zuid')
        : _(en: 'North', de: 'Nord', fr: 'Nord', it: 'Nord', nl: 'Noord');
    final east = lon < 0
        ? _(en: 'West', de: 'West', fr: 'Ouest', it: 'Ovest', nl: 'West')
        : _(en: 'East', de: 'Ost', fr: 'Est', it: 'Est', nl: 'Oost');
    String degrees(double d) =>
        d.abs().toStringAsFixed(5).replaceAll('.', language == 'en' ? '.' : ',');
    return '$north ${degrees(lat)}°, $east ${degrees(lon)}°';
  }

  String accuracy(String metres) => _(
    en: 'Accurate to $metres',
    de: 'Auf $metres genau',
    fr: 'Précision $metres',
    it: 'Precisione $metres',
    nl: 'Op $metres nauwkeurig',
  );

  String get inBrowser => _(
    en: 'Following in the browser',
    de: 'Schaut im Browser zu',
    fr: 'Suit dans le navigateur',
    it: 'Segue nel browser',
    nl: 'Kijkt mee in de browser',
  );

  // ------------------------------------------------------- what somebody does

  String sittingOut(String since) => _(
    en: 'Sitting out since $since',
    de: 'Fährt seit $since nicht mit',
    fr: 'Ne skie plus depuis $since',
    it: 'Non scia dalle $since',
    nl: 'Skiet niet mee sinds $since',
  );

  String get hidden => _(
    en: 'Position hidden',
    de: 'Standort verborgen',
    fr: 'Position masquée',
    it: 'Posizione nascosta',
    nl: 'Locatie verborgen',
  );

  String get noPosition => _(
    en: 'No position yet',
    de: 'Noch kein Standort',
    fr: 'Pas encore de position',
    it: 'Ancora nessuna posizione',
    nl: 'Nog geen locatie',
  );

  String ago(String span) =>
      _(en: '$span ago', de: 'vor $span', fr: 'il y a $span', it: '$span fa', nl: '$span geleden');

  String lastSeen(String span) => _(
    en: 'Last seen ${ago(span)}',
    de: 'Zuletzt gesehen ${ago(span)}',
    fr: 'Dernière position ${ago(span)}',
    it: 'Ultima posizione ${ago(span)}',
    nl: 'Laatst gezien ${ago(span)}',
  );

  String estimated(String span) => _(
    en: 'Last seen ${ago(span)}, estimated',
    de: 'Zuletzt gesehen ${ago(span)}, geschätzt',
    fr: 'Dernière position ${ago(span)}, estimation',
    it: 'Ultima posizione ${ago(span)}, stima',
    nl: 'Laatst gezien ${ago(span)}, geschat',
  );

  String get seenJustNow => _(
    en: 'Seen just now',
    de: 'Gerade gesehen',
    fr: 'Position reçue à l’instant',
    it: 'Posizione appena ricevuta',
    nl: 'Net gezien',
  );

  String onLift(String? name) => name == null
      ? _(
          en: 'On a lift',
          de: 'Im Lift',
          fr: 'Dans une remontée',
          it: 'Su un impianto',
          nl: 'In een lift',
        )
      : _(
          en: 'On $name',
          de: 'Im Lift $name',
          fr: 'Remontée $name',
          it: 'Sull’impianto $name',
          nl: 'In lift $name',
        );

  /// On a piste with a number [ref], or else a [name], or on none that is known.
  String skiing({String? ref, String? name}) => ref != null
      ? _(
          en: 'Skiing piste $ref',
          de: 'Fährt Piste $ref',
          fr: 'Skie sur la piste $ref',
          it: 'Scia sulla pista $ref',
          nl: 'Skiet op piste $ref',
        )
      : name != null
      ? _(
          en: 'Skiing $name',
          de: 'Fährt $name',
          fr: 'Skie sur $name',
          it: 'Scia su $name',
          nl: 'Skiet op $name',
        )
      : _(
          en: 'Skiing off piste',
          de: 'Fährt abseits der Piste',
          fr: 'Skie hors-piste',
          it: 'Scia fuori pista',
          nl: 'Skiet buiten de piste',
        );

  String standing({String? ref, String? name}) => ref != null
      ? _(
          en: 'Stopped on piste $ref',
          de: 'Steht auf Piste $ref',
          fr: 'À l’arrêt sur la piste $ref',
          it: 'In sosta sulla pista $ref',
          nl: 'Staat stil op piste $ref',
        )
      : name != null
      ? _(
          en: 'Stopped on $name',
          de: 'Steht auf $name',
          fr: 'À l’arrêt sur $name',
          it: 'In sosta su $name',
          nl: 'Staat stil op $name',
        )
      : _(
          en: 'Stopped on the slope',
          de: 'Steht auf der Piste',
          fr: 'À l’arrêt sur les pistes',
          it: 'In sosta sulle piste',
          nl: 'Staat stil op de piste',
        );

  /// How long until the [top] of the lift, or the bottom of the piste.
  String arrival(String span, {required bool top}) => _(
    en: '${top ? 'top' : 'bottom'} in ~$span',
    de: '${top ? 'oben' : 'unten'} in ~$span',
    fr: '${top ? 'en haut' : 'en bas'} dans ~$span',
    it: '${top ? 'in cima' : 'in fondo'} tra ~$span',
    nl: '${top ? 'boven' : 'beneden'} over ~$span',
  );

  String almostThere({required bool top}) => _(
    en: 'almost at the ${top ? 'top' : 'bottom'}',
    de: 'gleich ${top ? 'oben' : 'unten'}',
    fr: 'bientôt ${top ? 'en haut' : 'en bas'}',
    it: 'quasi ${top ? 'in cima' : 'in fondo'}',
    nl: 'bijna ${top ? 'boven' : 'beneden'}',
  );

  String shouldBeThere({required bool top}) => _(
    en: 'should be at the ${top ? 'top' : 'bottom'} by now',
    de: 'müsste schon ${top ? 'oben' : 'unten'} sein',
    fr: 'devrait déjà être ${top ? 'en haut' : 'en bas'}',
    it: 'dovrebbe già essere ${top ? 'in cima' : 'in fondo'}',
    nl: 'zou al ${top ? 'boven' : 'beneden'} moeten zijn',
  );

  /// With a [span] when the break has gone on for a while.
  String takingBreak([String? span]) => span == null
      ? _(
          en: 'Taking a break',
          de: 'Macht Pause',
          fr: 'En pause',
          it: 'In pausa',
          nl: 'Houdt pauze',
        )
      : _(
          en: 'Break for $span',
          de: 'Macht seit $span Pause',
          fr: 'En pause depuis $span',
          it: 'In pausa da $span',
          nl: 'Al $span pauze',
        );
}
