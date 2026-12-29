// ignore_for_file: annotate_overrides
import '../route/route_strings.dart';
import '../strings.dart';

class TextsNl extends Texts {
  const TextsNl();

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
