// ignore_for_file: annotate_overrides
import '../route/route_strings.dart';
import '../strings.dart';

class TextsFr extends Texts {
  const TextsFr();

  // changing a day
  String get notesTitle => 'Note et photos';
  String get noteTitle => 'Ta note';
  String get noteAdd => 'Écrire une note';
  String get noteEdit => 'Modifier la note';
  String get noteHint => 'Qu’est-ce qui a marqué ta journée ?';
  String get photosAdd => 'Ajouter des photos';
  String get photosFailed => 'Les photos n’ont pas pu être ajoutées. Réessaie.';
  String photo(int n, int all) => 'Photo $n sur $all';
  String get photoDelete => 'Supprimer la photo';
  String get photoDeleted => 'Photo supprimée';
  String get shareDay => 'Partager cette journée';
  String get sharePicture => 'Partager l’image';
  String get cutTitle => 'Couper le début ou la fin';
  String get cutText =>
      'Ce que tu coupes reste sur ce téléphone. Tu peux le récupérer ici à tout moment.';
  String get cutStart => 'Début';
  String get cutEnd => 'Fin';
  String get cutWhole => "Tout l'enregistrement";
  String get minuteEarlier => 'une minute plus tôt';
  String get minuteLater => 'une minute plus tard';
  String get splitTitle => 'Partager en deux';
  String get splitText => 'Tu obtiens deux journées, chacune avec ses chiffres.';
  String get splitAt => 'Début de la deuxième partie';
  String get splitSave => 'Partager ici';
  String get joinTitle => 'Réunir avec une autre';
  String get joinText => 'Quel enregistrement de cette journée en fait partie ?';
  String get undo => 'Annuler';
  String get dayCut => 'Enregistré';
  String get daySplit => 'Ce sont maintenant deux journées';
  String get dayJoined => "C'est maintenant une seule journée";
  String get dayDeleted => 'Journée supprimée';
  String get editFailed => "Ça n'a pas marché. Rien n'a changé.";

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
