/// Shared, platform-independent logic of Ski Together.
///
/// Everything here is pure Dart so that the app, the server and the map-data
/// tool use the same code, and so that all of it can be tested without a phone.
library;

export 'src/geo.dart';
export 'src/map_data.dart';
export 'src/matching.dart';
export 'src/models.dart';
export 'src/protocol.dart';
export 'src/ski_map.dart';
