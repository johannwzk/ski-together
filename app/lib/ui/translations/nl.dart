// ignore_for_file: annotate_overrides
import '../route/route_strings.dart';
import '../strings.dart';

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
  String get cutTitle => 'Begin of einde afknippen';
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
  String get editFailed => 'Dat lukte niet. Er is niets veranderd.';

  // backup
  String get backupTitle => 'Back-up';
  String get backupNever => 'Nog geen back-up';
  String backupSaved(String date) => 'Laatste back-up: $date';
  String get backupText =>
      'Al je dagen, instellingen en routes in één bestand. Bewaar het waar je wilt. Bij het terugzetten gaat nooit een dag verloren.';
  String get backupSave => 'Back-up opslaan';
  String get backupRestore => 'Back-up terugzetten';
  String get gpxSaveAll => 'Alle dagen opslaan als GPX';
  String get backupDone => 'Back-up opgeslagen.';
  String get gpxSaved => 'Dagen opgeslagen als GPX.';
  String get backupFailed => 'Dat is niet gelukt. Is er genoeg ruimte vrij?';
  String get backupTooNew => 'Deze back-up komt van een nieuwere versie. Werk eerst de app bij.';
}

class RouteTextsNl extends RouteTexts {
  const RouteTextsNl();
}
