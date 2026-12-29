import 'package:ski_core/ski_core.dart';

import '../../app_api.dart';

/// Without GPS the newest fix says where I was, no longer how fast or how high I am.
extension LiveNow on LiveSnapshot {
  TrackPoint? get current => gpsOk ? last : null;
  double? get currentSlope => gpsOk ? slopeDeg : null;
}
