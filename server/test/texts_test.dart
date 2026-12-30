import 'dart:io';

import 'package:ski_core/ski_core.dart';
import 'package:ski_together_server/src/groups.dart';
import 'package:ski_together_server/src/texts.dart';
import 'package:test/test.dart';

void main() {
  test('takes the language that the browser likes best', () {
    String chosen(String? header) => Texts.accepted(header).language;
    expect(chosen('de-AT,de;q=0.9,en;q=0.8'), 'de');
    expect(chosen('fr'), 'fr');
    expect(chosen('IT-ch'), 'it');
    expect(chosen('en;q=0.5, nl;q=0.7'), 'nl');
    expect(chosen('sv-SE,sv;q=0.9,de;q=0.4,en;q=0.3'), 'de', reason: 'Swedish is not there');
    expect(chosen('de;q=0,en;q=0.1'), 'en');
    expect(chosen('pl,*;q=0.5'), 'en');
    for (final odd in [null, '', ',;q=,', 'de;q=lots', 'english', '<b>']) {
      expect(chosen(odd), 'en', reason: '$odd');
    }
  });

  test('names of meeting points that the app made up are in the own language', () {
    const de = Texts('de'), fr = Texts('fr'), it = Texts('it'), nl = Texts('nl');
    expect(de.meetTitle(''), 'Treffpunkt');
    expect(de.meetTitle('Top of Versingbahn'), 'Bergstation Versingbahn');
    expect(nl.meetTitle('Bottom of Versingbahn'), 'Dalstation Versingbahn');
    expect(fr.meetTitle('Where piste 31 meets piste 34'), 'Où la piste 31 rejoint la piste 34');
    expect(it.meetTitle('Where piste 31 meets Traverse'), 'Dove la pista 31 incontra Traverse');
    expect(it.meetTitle('Piste 11'), 'Pista 11');
    expect(it.meetTitle('Restaurant'), 'Ristorante');
    expect(fr.meetTitle('Chez Paul'), 'Chez Paul', reason: 'somebody typed it');
    expect(const Texts('en').meetTitle('Top of Versingbahn'), 'Top of Versingbahn');
  });

  test('messages and calls for help are in the words of the app', () {
    for (final language in Texts.languages) {
      final t = Texts(language);
      final app = File(
        language == 'en'
            ? '../app/lib/ui/strings.dart'
            : '../app/lib/ui/translations/$language.dart',
      ).readAsStringSync();
      for (final text in [
        for (final kind in MessageKind.values) t.message(kind),
        for (final number in EmergencyNumber.values) t.emergencyNumber(number),
        t.needsHelp(r'$by'),
        t.friendNeedsHelp('?').replaceAll(t.ago('?'), r'$ago'),
        t.isOnTheWay(r'$by'),
        t.youAreOnYourWay,
        t.helpWhereUnknown,
        t.call(r'$number'),
        t.accuracy(r'$metres'),
        t.inBrowser,
        for (final part in t.coordinates(47, 10).split(', ')) part.split(' ').first,
        for (final part in t.coordinates(-47, -10).split(', ')) part.split(' ').first,
      ]) {
        expect(app, contains(text), reason: language);
      }
    }
  });

  test('says how long a shared place stays after the page is closed', () {
    final minutes = matches('\\b${GroupRegistry.followerPositionLifetime.inMinutes}\\b');
    for (final language in Texts.languages) {
      expect(Texts(language).shareNote, minutes);
      expect(Texts(language).sharingNote, minutes);
    }
  });

  test('the pages have no texts of their own', () {
    // A few words of English that would be left over in a page of another language.
    final words = RegExp(r"\b(your|you|the group|friends|tap|please|no connection)\b");
    for (final path in [
      'lib/src/invite_page.dart',
      'lib/src/follow_page.dart',
      for (final f in Directory('web').listSync())
        if (f.path.endsWith('.dart')) f.path,
    ]) {
      final lines = File(path).readAsLinesSync().where((l) => !l.trimLeft().startsWith('//'));
      for (final line in lines) {
        for (final text in RegExp("'[^']*'").allMatches(line)) {
          expect(text[0]!.toLowerCase(), isNot(contains(words)), reason: '$path: $line');
        }
      }
    }
  });
}
