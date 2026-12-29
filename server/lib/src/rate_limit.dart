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
