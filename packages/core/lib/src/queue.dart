/// Hands out nodes, the cheapest first.
class CostQueue {
  final _heap = <(double, int)>[];

  bool get isNotEmpty => _heap.isNotEmpty;

  void add(double cost, int node) {
    var i = _heap.length;
    _heap.add((cost, node));
    while (i > 0) {
      final parent = (i - 1) >> 1;
      if (_heap[parent].$1 <= cost) break;
      _heap[i] = _heap[parent];
      i = parent;
    }
    _heap[i] = (cost, node);
  }

  (double, int) removeFirst() {
    final first = _heap.first;
    final last = _heap.removeLast();
    if (_heap.isEmpty) return first;
    var i = 0;
    while (true) {
      var child = 2 * i + 1;
      if (child >= _heap.length) break;
      if (child + 1 < _heap.length && _heap[child + 1].$1 < _heap[child].$1) child++;
      if (_heap[child].$1 >= last.$1) break;
      _heap[i] = _heap[child];
      i = child;
    }
    _heap[i] = last;
    return first;
  }
}
