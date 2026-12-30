import 'geo.dart';

/// A place somebody has marked on the map for themselves.
class OwnPlace {
  const OwnPlace(this.at, this.label);

  final GeoPoint at;

  /// What was typed, or the English name the app has made up.
  final String label;

  Map<String, Object?> toJson() => {
        'lat': at.lat,
        'lon': at.lon,
        'ele': ?at.ele,
        'label': label,
      };

  static OwnPlace fromJson(Map<String, Object?> j) => OwnPlace(
        GeoPoint(
          (j['lat'] as num).toDouble(),
          (j['lon'] as num).toDouble(),
          (j['ele'] as num?)?.toDouble(),
        ),
        j['label'] as String,
      );

  @override
  bool operator ==(Object other) =>
      other is OwnPlace && other.at == at && other.label == label;

  @override
  int get hashCode => Object.hash(at, label);
}
