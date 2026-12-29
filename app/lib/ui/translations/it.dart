// ignore_for_file: annotate_overrides
import '../route/route_strings.dart';
import '../strings.dart';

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
  String get cutTitle => 'Taglia inizio o fine';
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
  String get joinTitle => "Unisci a un'altra";
  String get joinText => 'Quale registrazione di questa giornata ne fa parte?';
  String get undo => 'Annulla';
  String get dayCut => 'Salvato';
  String get daySplit => 'Ora sono due giornate';
  String get dayJoined => 'Ora è una sola giornata';
  String get dayDeleted => 'Giornata eliminata';
  String get editFailed => 'Non ha funzionato. Non è cambiato nulla.';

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
