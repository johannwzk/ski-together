// ignore_for_file: annotate_overrides
import '../route/route_strings.dart';
import '../strings.dart';

class TextsIt extends Texts {
  const TextsIt();

  // backup
  String get backupTitle => 'Backup';
  String get backupNever => 'Ancora nessun backup';
  String backupSaved(String date) => 'Ultimo backup: $date';
  String get backupText =>
      'Tutti i giorni, le impostazioni e i percorsi in un solo file. Salvalo dove vuoi. Il ripristino non cancella mai un giorno.';
  String get backupSave => 'Salva backup';
  String get backupRestore => 'Ripristina backup';
  String get gpxSaveAll => 'Salva tutti i giorni come GPX';
  String get backupDone => 'Backup salvato.';
  String get gpxSaved => 'Giorni salvati come GPX.';
  String get backupFailed => 'Non ha funzionato. C’è abbastanza spazio libero?';
  String get backupTooNew =>
      'Questo backup viene da una versione più recente. Prima aggiorna l’app.';
}

class RouteTextsIt extends RouteTexts {
  const RouteTextsIt();
}
