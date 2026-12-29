import 'dart:io';

/// Under which name limits count an address. With IPv6 everybody has a whole /64 network, so
/// single addresses would limit nobody.
String clientKey(String address) {
  final ip = InternetAddress.tryParse(address);
  if (ip == null || ip.type != InternetAddressType.IPv6) return address;
  final bytes = ip.rawAddress;
  final isIPv4 = bytes.take(10).every((b) => b == 0) && bytes[10] == 0xff && bytes[11] == 0xff;
  return isIPv4 ? bytes.skip(12).join('.') : '${bytes.take(8).join('.')}/64';
}

/// Allows [burst] requests at once and refills one every [refill].
class RateLimiter {
  RateLimiter({required this.burst, required this.refill, DateTime Function()? now})
      : _now = now ?? DateTime.now;

  final int burst;
  final Duration refill;
  final DateTime Function() _now;
  final Map<String, ({double tokens, DateTime at})> _buckets = {};

  bool allow(String key) {
    final now = _now();
    final b = _buckets[key];
    final refilled = b == null
        ? burst.toDouble()
        : b.tokens + now.difference(b.at).inMilliseconds / refill.inMilliseconds;
    final tokens = refilled > burst ? burst.toDouble() : refilled;
    if (tokens < 1) {
      _buckets[key] = (tokens: tokens, at: now);
      return false;
    }
    _buckets[key] = (tokens: tokens - 1, at: now);
    return true;
  }

  /// Forgets everyone whose allowance is full again.
  void sweep() {
    final now = _now();
    _buckets.removeWhere((_, b) =>
        b.tokens + now.difference(b.at).inMilliseconds / refill.inMilliseconds >= burst);
  }
}
