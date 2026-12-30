import 'geo.dart';

/// A number that reaches the rescue service.
enum EmergencyNumber {
  /// The mountain rescue in Austria.
  mountainRescue('140'),

  /// Works all over Europe.
  europe('112');

  const EmergencyNumber(this.number);

  final String number;
}

/// The numbers to call at a place, the best one for the mountains first.
/// Without a place only the one that works everywhere.
List<EmergencyNumber> emergencyNumbers(GeoPoint? at) => at != null && _inAustria(at)
    ? const [EmergencyNumber.mountainRescue, EmergencyNumber.europe]
    : const [EmergencyNumber.europe];

/// Mountain rescue answers 140 only in Austria. Drawn some kilometres outside the
/// border: just beyond it the phone may well be in an Austrian network.
const _austria = [
  (47.62, 9.50),
  (47.62, 9.95),
  (47.47, 10.05),
  (47.47, 10.42),
  (47.63, 10.45),
  (47.63, 10.90),
  (47.48, 11.00),
  (47.50, 11.35),
  (47.68, 11.55),
  (47.68, 12.15),
  (47.78, 12.25),
  (47.78, 12.85),
  (47.92, 12.85),
  (48.25, 12.70),
  (48.62, 13.35),
  (48.85, 13.80),
  (48.68, 14.60),
  (49.10, 14.95),
  (48.80, 17.00),
  (48.00, 17.25),
  (47.65, 17.15),
  (47.35, 16.60),
  (46.80, 16.20),
  (46.60, 15.95),
  (46.55, 14.95),
  (46.36, 14.60),
  (46.40, 14.15),
  (46.50, 13.95),
  (46.50, 13.65),
  (46.58, 12.70),
  (46.62, 12.30),
  (46.85, 12.05),
  (46.95, 11.75),
  (46.90, 11.35),
  (46.70, 11.10),
  (46.72, 10.70),
  (46.80, 10.40),
  (46.78, 10.05),
  (46.97, 9.80),
  (47.00, 9.55),
  (47.25, 9.45),
];

bool _inAustria(GeoPoint p) {
  var inside = false;
  for (var i = 0, j = _austria.length - 1; i < _austria.length; j = i++) {
    final (latA, lonA) = _austria[i];
    final (latB, lonB) = _austria[j];
    if (latA > p.lat != latB > p.lat &&
        p.lon < (lonB - lonA) * (p.lat - latA) / (latB - latA) + lonA) {
      inside = !inside;
    }
  }
  return inside;
}
