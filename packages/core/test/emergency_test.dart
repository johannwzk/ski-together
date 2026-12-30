import 'package:ski_core/ski_core.dart';
import 'package:test/test.dart';

void main() {
  List<String> numbers(GeoPoint? at) => [for (final n in emergencyNumbers(at)) n.number];

  test('112 always comes first, 140 only clearly inside Austria', () {
    expect(numbers(null), ['112']);
    for (final (name, lat, lon) in [
      ('See', 47.08, 10.47),
      ('Ischgl', 47.01, 10.29),
      ('St. Anton', 47.13, 10.26),
      ('Montafon', 47.03, 9.93),
      ('Lermoos', 47.40, 10.88),
      ('Sölden', 46.97, 10.98),
      ('Hintertux', 47.08, 11.67),
      ('Sillian', 46.74, 12.42),
      ('Waidring', 47.60, 12.56),
      ('Schladming', 47.36, 13.68),
      ('Hochkar', 47.72, 14.91),
    ]) {
      expect(numbers(GeoPoint(lat, lon)), ['112', '140'], reason: name);
    }
    for (final (name, lat, lon) in [
      ('Garmisch', 47.49, 11.10),
      ('Zugspitze', 47.42, 10.98),
      ('Oberstdorf', 47.41, 10.28),
      ('Fellhorn', 47.34, 10.22),
      ('Reit im Winkl', 47.68, 12.47),
      ('Berchtesgaden', 47.63, 13.00),
      ('Samnaun', 46.95, 10.36),
      ('Idalp, next to Samnaun', 46.98, 10.32),
      ('Malbun', 47.10, 9.61),
      ('Davos', 46.80, 9.83),
      ('Livigno', 46.54, 10.13),
      ('Reschen', 46.83, 10.51),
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
