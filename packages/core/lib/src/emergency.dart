import 'geo.dart';

/// A number that reaches the rescue service.
enum EmergencyNumber {
  /// Works all over Europe.
  europe('112'),

  /// The mountain rescue in Austria.
  mountainRescue('140');

  const EmergencyNumber(this.number);

  final String number;
}

/// The numbers to call at a place. The first works everywhere, so it is never left
/// out and never second. Pass null for a place that is not known for certain now.
List<EmergencyNumber> emergencyNumbers(GeoPoint? at) => at != null && _inAustria(at)
    ? const [EmergencyNumber.europe, EmergencyNumber.mountainRescue]
    : const [EmergencyNumber.europe];

/// Mountain rescue answers 140 only in Austria. Drawn at least 2.5 km inside the border,
/// so that no neighbour is in it, not even half of an area on both sides of the ridge
/// (made from the borders of Natural Earth, which are in the public domain).
const _austria = [
  (47.27, 9.59),
  (47.50, 9.91),
  (47.27, 10.10),
  (47.24, 10.16),
  (47.24, 10.26),
  (47.29, 10.36),
  (47.40, 10.49),
  (47.50, 10.49),
  (47.48, 10.80),
  (47.36, 10.96),
  (47.36, 11.24),
  (47.49, 11.58),
  (47.59, 12.50),
  (47.64, 12.64),
  (47.53, 12.74),
  (47.44, 12.91),
  (47.43, 13.02),
  (47.48, 13.09),
  (47.67, 13.12),
  (47.86, 13.04),
  (48.09, 12.80),
  (48.27, 13.29),
  (48.49, 13.75),
  (48.59, 13.85),
  (48.52, 14.32),
  (48.54, 14.70),
  (48.94, 15.33),
  (48.71, 16.07),
  (48.68, 16.85),
  (48.36, 16.79),
  (47.91, 17.03),
  (47.87, 16.95),
  (47.73, 17.00),
  (47.79, 16.56),
  (47.68, 16.36),
  (47.63, 16.37),
  (47.59, 16.60),
  (47.44, 16.42),
  (47.34, 16.37),
  (47.04, 16.25),
  (46.83, 15.92),
  (46.63, 14.82),
  (46.45, 14.54),
  (46.60, 13.49),
  (46.72, 12.43),
  (46.89, 12.31),
  (47.11, 12.24),
  (47.12, 12.19),
  (47.00, 11.16),
  (46.93, 11.05),
  (46.81, 10.97),
  (47.03, 10.38),
  (47.01, 10.30),
  (46.88, 10.12),
  (47.05, 9.89),
  (47.09, 9.67),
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
