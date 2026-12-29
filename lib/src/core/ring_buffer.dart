import 'dart:collection';

/// A fixed-capacity FIFO buffer: adding beyond [capacity] drops the oldest item.
class RingBuffer<T> {
  RingBuffer(int capacity)
    : assert(capacity > 0, 'capacity must be positive'),
      _capacity = capacity;

  final Queue<T> _queue = Queue<T>();
  int _capacity;

  int get capacity => _capacity;
  int get length => _queue.length;
  bool get isEmpty => _queue.isEmpty;

  /// Changes the capacity, dropping the oldest items if needed.
  set capacity(int value) {
    assert(value > 0, 'capacity must be positive');
    _capacity = value;
    _trim();
  }

  /// Adds [item]. Returns the evicted item, if any.
  T? add(T item) {
    _queue.addLast(item);
    return _trim();
  }

  T? _trim() {
    T? evicted;
    while (_queue.length > _capacity) {
      evicted = _queue.removeFirst();
    }
    return evicted;
  }

  void clear() => _queue.clear();

  /// Snapshot, oldest first.
  List<T> toList() => List<T>.unmodifiable(_queue);

  void removeWhere(bool Function(T item) test) => _queue.removeWhere(test);
}
