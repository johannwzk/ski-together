import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

void main() {
  List<String> numbers(GeoPoint? at) => [for (final n in emergencyNumbers(at)) n.number];

  test('112 works everywhere, 140 comes first in Austria', () {
    expect(numbers(null), ['112']);
    for (final (name, lat, lon) in [
      ('Silvretta', 47.00, 10.28),
      ('St. Anton', 47.13, 10.26),
      ('Montafon', 47.03, 9.93),
      ('Kleinwalsertal', 47.35, 10.17),
      ('Hochgurgl', 46.90, 11.05),
      ('Hintertux', 47.08, 11.67),
      ('Sillian', 46.74, 12.42),
      ('Nassfeld', 46.56, 13.27),
      ('Waidring', 47.60, 12.56),
      ('Schladming', 47.36, 13.68),
      ('Hochkar', 47.72, 14.91),
    ]) {
      expect(numbers(GeoPoint(lat, lon)), ['140', '112'], reason: name);
    }
    for (final (name, lat, lon) in [
      ('Davos', 46.80, 9.83),
      ('Livigno', 46.54, 10.13),
      ('Kronplatz', 46.74, 11.96),
      ('Meran 2000', 46.68, 11.25),
      ('Les Trois Vallées', 45.33, 6.58),
      ('Kranjska Gora', 46.48, 13.78),
      ('Munich', 48.14, 11.58),
    ]) {
      expect(numbers(GeoPoint(lat, lon)), ['112'], reason: name);
    }
  });
}
