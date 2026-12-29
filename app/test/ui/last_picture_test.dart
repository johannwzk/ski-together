import 'package:flutter_test/flutter_test.dart';
import 'package:skitogether/ui/map/last_picture.dart';

void main() {
  /// Pictures drawn when every one of them makes the map say [says] times that
  /// all is loaded.
  int drawn(LastPicture last, {required int says}) {
    var pictures = 0;
    for (var waiting = 1; waiting > 0; waiting--) {
      if (!last.loaded()) continue;
      pictures++;
      waiting += says;
      if (pictures > 100) fail('never comes to rest');
    }
    return pictures;
  }

  test('one more picture for a change, then rest', () {
    final last = LastPicture()..changed();
    expect(drawn(last, says: 1), 1);
  });

  test('comes to rest even if the map says so more often than it was drawn', () {
    for (final says in [2, 3, 10]) {
      final last = LastPicture()..changed();
      expect(drawn(last, says: says), LastPicture.mostPerChange, reason: '$says');
      expect(last.loaded(), isFalse);
    }
  });

  test('nothing without a change', () {
    final last = LastPicture();
    expect(last.loaded(), isFalse);
    last.changed();
    drawn(last, says: 10);
    expect([for (var i = 0; i < 20; i++) last.loaded()], everyElement(isFalse));
  });

  test('a map that is loaded for the second time, with the slow lines, is drawn again', () {
    final last = LastPicture()..changed();
    expect(drawn(last, says: 1), 1);
    expect(drawn(last, says: 1), 1);
  });

  test('a change while the last picture is on its way gets its own', () {
    final last = LastPicture()..changed();
    expect(last.loaded(), isTrue);
    last.changed();
    expect(last.loaded(), isTrue);
  });
}
