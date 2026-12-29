// ignore_for_file: annotate_overrides
import '../route/route_strings.dart';
import '../strings.dart';

class TextsFr extends Texts {
  const TextsFr();

  // backup
  String get backupTitle => 'Sauvegarde';
  String get backupNever => 'Pas encore de sauvegarde';
  String backupSaved(String date) => 'Dernière sauvegarde : $date';
  String get backupText =>
      'Tous tes jours, réglages et itinéraires dans un seul fichier. Garde-le où tu veux. La restauration n’efface jamais un jour.';
  String get backupSave => 'Sauvegarder';
  String get backupRestore => 'Restaurer';
  String get gpxSaveAll => 'Exporter tous les jours en GPX';
  String get backupDone => 'Sauvegarde enregistrée.';
  String get gpxSaved => 'Jours enregistrés en GPX.';
  String get backupFailed => 'Ça n’a pas marché. Y a-t-il assez de place ?';
  String get backupTooNew =>
      'Cette sauvegarde vient d’une version plus récente. Mets d’abord l’app à jour.';
}

class RouteTextsFr extends RouteTexts {
  const RouteTextsFr();
}
