/// Shared, platform-independent logic of Ski Together.
///
/// Everything here is pure Dart so that the app, the server and the map-data
/// tool use the same code, and so that all of it can be tested without a phone.
library;

export 'src/emergency.dart';
export 'src/for_today.dart';
export 'src/forecast.dart';
export 'src/geo.dart';
export 'src/gpx.dart';
export 'src/heights.dart';
export 'src/junctions.dart' show Junction;
export 'src/lift_times.dart';
export 'src/map_data.dart' hide packLine, unpackLine;
export 'src/map_lines.dart';
export 'src/map_point.dart' hide findPointAt;
export 'src/matching.dart';
export 'src/meet.dart';
export 'src/models.dart';
export 'src/own_place.dart';
export 'src/pace.dart';
export 'src/panorama.dart';
export 'src/patrol.dart';
export 'src/piste_features.dart';
export 'src/planner.dart';
export 'src/protocol.dart';
export 'src/route_progress.dart';
export 'src/router.dart';
export 'src/search.dart';
export 'src/segmentation.dart';
export 'src/short_breaks.dart';
export 'src/ski_map.dart';
export 'src/spatial.dart' show LineGrid, insideRing, thinTrack;
export 'src/stats.dart' hide maxSpeedOf, measureSegment;
export 'src/steepness.dart' hide groundSlopeDeg, slopeOf;
export 'src/track_profile.dart';
export 'src/waiting.dart';
